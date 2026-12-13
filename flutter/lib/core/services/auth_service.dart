import 'dart:convert';
import 'dart:async';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../constants/auth_constants.dart';
import '../constants/auth_labels.dart';
import '../logging/app_logger.dart';
import '../models/user.dart';
import '../storage/database.dart';
import 'password_service.dart';

enum AuthStatus {
  initializing,
  setupRequired,
  signedOut,
  authenticated,
  passwordRequired,
  recovery,
}

class AuthSnapshot {
  const AuthSnapshot(this.status, {this.user, this.permissions = const {}});

  final AuthStatus status;
  final User? user;
  final Set<String> permissions;
}

/// One local account/session authority. Callers cannot supply an actor identity.
class AuthService {
  AuthService(
    this.database, {
    this.passwords = const PasswordService(),
    DateTime Function()? clock,
    this.idleTimeout = AuthConstants.idleTimeout,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());
  final AppDatabase database;
  final PasswordService passwords;
  final DateTime Function() _clock;
  final Duration idleTimeout;
  String? _userId;
  String? _sessionHash;
  DateTime? _lastActivity;
  String? _dummyHash;
  String? _teamSignature;
  bool _busy = false;
  bool _disposed = false;
  Future<void>? _idle;
  int _failures = 0;
  DateTime? _blockedUntil;
  int _generation = 0;

  bool get busy => _busy;

  bool get hasSession => _userId != null;

  int get generation => _generation;

  String get _now => _clock().toUtc().toIso8601String();
  static const _userSelect =
      'SELECT u.*, r.code AS role_code FROM users u JOIN roles r ON r.id = u.role_id';

  Future<T> _exclusive<T>(Future<T> Function() operation) async {
    while (_busy) {
      await _idle;
    }
    if (_disposed) throw const AccountFailure(AuthLabels.sessionExpired);
    final done = Completer<void>();
    _idle = done.future;
    _busy = true;
    try {
      return await operation();
    } on AccountFailure {
      rethrow;
    } catch (error) {
      // Database exception text can include bound credential values. Never log it.
      AppLogger.log(
        LogCategory.error,
        'Account operation failed (${error.runtimeType})',
      );
      throw const AccountFailure(AuthLabels.unexpected);
    } finally {
      _busy = false;
      _idle = null;
      done.complete();
    }
  }

  Future<T> _credentialOperation<T>(Future<T> Function() operation) {
    if (_busy) return Future.error(const AccountFailure(AuthLabels.busy));
    return _exclusive(operation);
  }

  Future<void> _audit(
    DatabaseExecutor db,
    String action,
    String target, {
    String? actor,
    Map<String, Object?> metadata = const {},
  }) => db
      .insert('security_audit', {
        'id': const Uuid().v4(),
        'action': action,
        'actor_id': actor,
        'target_user_id': target,
        'occurred_at': _now,
        'metadata_json': jsonEncode(metadata),
      })
      .then((_) {});

  Future<AuthStatus> _setupStatus(DatabaseExecutor db) async {
    final users =
        (await db.rawQuery('SELECT COUNT(*) AS n FROM users')).single['n']
            as int;
    final marker = await db.query(
      'app_metadata',
      where: 'key = ?',
      whereArgs: ['initial_admin_created'],
    );
    if (users == 0 && marker.isEmpty) return AuthStatus.setupRequired;
    final admins =
        (await db.rawQuery(
              "SELECT COUNT(*) AS n FROM users u JOIN roles r ON u.role_id=r.id WHERE r.code=? AND u.active=1",
              [UserRole.administrator.code],
            )).single['n']
            as int;
    return admins == 0 ? AuthStatus.recovery : AuthStatus.signedOut;
  }

  Future<AuthSnapshot> initialize() => _exclusive(() async {
    final db = await database.open();
    _clearSession(); // Restarts never restore an authenticated user.
    return AuthSnapshot(await _setupStatus(db));
  });

  void _clearSession() {
    _teamSignature = null;
    _userId = null;
    _sessionHash = null;
    _lastActivity = null;
    _generation++;
  }

  void touch() {
    if (_lastActivity != null &&
        _clock().difference(_lastActivity!) >= idleTimeout) {
      return;
    }
    if (_userId != null) _lastActivity = _clock();
  }

  void dispose() {
    _disposed = true;
    _clearSession();
  }

  Future<void> close() async {
    dispose();
    while (_busy) {
      await _idle;
    }
  }

  void _startSession(User user, String hash) {
    if (_disposed) throw const AccountFailure(AuthLabels.sessionExpired);
    _userId = user.id;
    _sessionHash = hash;
    _lastActivity = _clock();
    _generation++;
  }

  Future<Map<String, Object?>> _sessionRow(
    DatabaseExecutor db, {
    bool allowPasswordChange = false,
  }) async {
    final id = _userId;
    if (id == null ||
        _lastActivity == null ||
        _clock().difference(_lastActivity!) >= idleTimeout) {
      _clearSession();
      throw const AccountFailure(AuthLabels.sessionExpired);
    }
    final rows = await db.rawQuery('$_userSelect WHERE u.id = ?', [id]);
    if (rows.isEmpty ||
        rows.single['active'] != 1 ||
        rows.single['password_hash'] != _sessionHash) {
      _clearSession();
      throw const AccountFailure(AuthLabels.sessionExpired);
    }
    if (!allowPasswordChange && rows.single['must_change_password'] == 1) {
      throw const AccountFailure(AuthLabels.forcePassword);
    }
    return rows.single;
  }

  Future<Set<String>> _permissions(DatabaseExecutor db, String roleId) async =>
      (await db.rawQuery(
            '''
    SELECT p.code FROM permissions p JOIN role_permissions rp ON p.id=rp.permission_id WHERE rp.role_id=?''',
            [roleId],
          ))
          .map((row) => row['code'] as String)
          .where(Permissions.definitions.containsKey)
          .toSet();

  Future<User> _require(
    DatabaseExecutor db,
    String permission, {
    bool admin = false,
  }) async {
    final row = await _sessionRow(db);
    final user = User.fromRow(row);
    final permissions = await _permissions(db, user.roleId);
    if (!permissions.contains(permission) ||
        (admin && user.role != UserRole.administrator)) {
      throw const AccountFailure(AuthLabels.denied);
    }
    return user;
  }

  Future<AuthSnapshot> _snapshot(DatabaseExecutor db) async {
    final row = await _sessionRow(db, allowPasswordChange: true);
    final user = User.fromRow(row);
    if ((await db.rawQuery(
      "SELECT 1 FROM sqlite_master WHERE type='table' AND name='team_members'",
    )).isNotEmpty) {
      final teams = await db.rawQuery(
        'SELECT m.team_id FROM team_members m JOIN teams t ON t.id=m.team_id WHERE m.user_id=? AND t.active=1 ORDER BY m.team_id',
        [user.id],
      );
      final signature = teams.map((row) => row['team_id']).join('|');
      if (_teamSignature != null && _teamSignature != signature) _generation++;
      _teamSignature = signature;
    }
    return AuthSnapshot(
      user.mustChangePassword
          ? AuthStatus.passwordRequired
          : AuthStatus.authenticated,
      user: user,
      permissions: Set.unmodifiable(await _permissions(db, user.roleId)),
    );
  }

  Future<AuthSnapshot> refreshCurrentUser() => _exclusive(() async {
    final db = await database.open();
    if (_userId == null) return AuthSnapshot(await _setupStatus(db));
    try {
      return await _snapshot(db);
    } on AccountFailure {
      return AuthSnapshot(await _setupStatus(db));
    }
  });

  /// Runs a domain operation with a freshly validated session in one SQLite
  /// transaction. Actor identity and permissions never come from a widget.
  Future<T> authorizedTransaction<T>(
    Future<T> Function(Transaction db, User actor, Set<String> permissions)
    operation,
  ) => _exclusive(() async {
    final db = await database.open();
    return db.transaction((txn) async {
      final actor = User.fromRow(await _sessionRow(txn));
      return operation(txn, actor, await _permissions(txn, actor.roleId));
    });
  });

  /// Non-transactional exclusive access for VACUUM/restore. All normal account
  /// and domain operations wait for this operation, then revalidate their session.
  Future<T> administratorMaintenance<T>(
    Future<T> Function(Database db, User actor) work,
  ) => _exclusive(() async {
    final db = await database.open();
    final actor = await _require(db, Permissions.manageSettings, admin: true);
    return work(db, actor);
  });

  static String username(String value) {
    final normalized = value.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9][a-z0-9_.-]{2,39}$').hasMatch(normalized)) {
      throw const AccountFailure(
        'Use 3–40 letters, digits, dots, underscores or hyphens for username. Start with a letter or digit.',
      );
    }
    return normalized;
  }

  static String? email(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    if (normalized.length > 254 ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(normalized)) {
      throw const AccountFailure(
        'Enter a valid email address or leave it blank.',
      );
    }
    return normalized;
  }

  static String name(String value) {
    final result = value.trim();
    if (result.isEmpty || result.length > 100) {
      throw const AccountFailure('Full name must contain 1–100 characters.');
    }
    return result;
  }

  Future<void> _unique(
    DatabaseExecutor db,
    String login,
    String? mail, {
    String? except,
  }) async {
    if ((await db.query(
      'users',
      columns: ['id'],
      where: 'username=? AND id != ?',
      whereArgs: [login, except ?? ''],
    )).isNotEmpty) {
      throw const AccountFailure(AuthLabels.duplicateUsername);
    }
    if (mail != null &&
        (await db.query(
          'users',
          columns: ['id'],
          where: 'email=? AND id != ?',
          whereArgs: [mail, except ?? ''],
        )).isNotEmpty) {
      throw const AccountFailure(AuthLabels.duplicateEmail);
    }
  }

  Future<String> _roleId(DatabaseExecutor db, UserRole role) async =>
      (await db.query(
            'roles',
            columns: ['id'],
            where: 'code=?',
            whereArgs: [role.code],
          )).single['id']
          as String;

  Future<AuthSnapshot> setup({
    required String fullName,
    required String login,
    required String mail,
    required String password,
  }) => _credentialOperation(() async {
    final userName = username(login),
        displayName = name(fullName),
        address = email(mail);
    final hash = await passwords.hash(password);
    final db = await database.open();
    final user = await db.transaction((txn) async {
      if (await _setupStatus(txn) != AuthStatus.setupRequired) {
        throw const AccountFailure(AuthLabels.recoveryDetail);
      }
      await _unique(txn, userName, address);
      final id = const Uuid().v4();
      await txn.insert('users', {
        'id': id,
        'username': userName,
        'email': address,
        'name': displayName,
        'password_hash': hash,
        'role_id': await _roleId(txn, UserRole.administrator),
        'active': 1,
        'must_change_password': 0,
        'last_login_at': _now,
        'created_at': _now,
        'updated_at': _now,
      });
      await txn.insert('app_metadata', {
        'key': 'initial_admin_created',
        'value': id,
        'created_at': _now,
      });
      await _audit(txn, 'initial_admin_created', id, actor: id);
      return User.fromRow(
        (await txn.rawQuery('$_userSelect WHERE u.id=?', [id])).single,
      );
    });
    _startSession(user, hash);
    AppLogger.log(LogCategory.auth, 'Initial administrator created');
    return _snapshot(db);
  });

  Future<AuthSnapshot> login(
    String identity,
    String password,
  ) => _credentialOperation(() async {
    _clearSession(); // No failed attempt can retain a previously signed-in user.
    AppLogger.log(LogCategory.auth, 'Login attempt');
    if (_blockedUntil != null && _clock().isBefore(_blockedUntil!)) {
      throw const AccountFailure(AuthLabels.invalidCredentials);
    }
    if (_blockedUntil != null) {
      _blockedUntil = null;
      _failures = 0;
    }
    final db = await database.open();
    if (await _setupStatus(db) != AuthStatus.signedOut) {
      throw const AccountFailure(AuthLabels.invalidCredentials);
    }
    final normalized = identity.trim().toLowerCase();
    final rows = await db.rawQuery(
      '$_userSelect WHERE u.username=? OR u.email=? LIMIT 1',
      [normalized, normalized],
    );
    _dummyHash ??= await passwords.hash(const Uuid().v4());
    final hash = rows.isEmpty
        ? _dummyHash!
        : rows.single['password_hash'] as String;
    final valid = await passwords.verify(password, hash);
    if (!valid || rows.isEmpty || rows.single['active'] != 1) {
      _failures++;
      if (_failures >= AuthConstants.loginFailures) {
        _blockedUntil = _clock().add(AuthConstants.loginCooldown);
      }
      AppLogger.log(LogCategory.auth, 'Authentication failed');
      throw const AccountFailure(AuthLabels.invalidCredentials);
    }
    final user = await db.transaction((txn) async {
      // Re-check after expensive hashing; an admin may have reset/deactivated it.
      final row = (await txn.rawQuery('$_userSelect WHERE u.id=?', [
        rows.single['id'],
      ])).single;
      if (row['active'] != 1 || row['password_hash'] != hash) {
        throw const AccountFailure(AuthLabels.invalidCredentials);
      }
      await txn.update(
        'users',
        {'last_login_at': _now},
        where: 'id=?',
        whereArgs: [row['id']],
      );
      await _audit(
        txn,
        'login',
        row['id'] as String,
        actor: row['id'] as String,
      );
      return User.fromRow({...row, 'last_login_at': _now});
    });
    _failures = 0;
    _blockedUntil = null;
    _startSession(user, hash);
    AppLogger.log(LogCategory.auth, 'Authentication succeeded');
    return _snapshot(db);
  });

  Future<AuthSnapshot> logout({String reason = 'user'}) => _exclusive(() async {
    final id = _userId;
    _clearSession(); // Clear even if audit persistence fails.
    if (id != null) {
      final db = await database.open();
      await db.transaction(
        (txn) =>
            _audit(txn, 'logout', id, actor: id, metadata: {'reason': reason}),
      );
    }
    AppLogger.log(LogCategory.auth, 'Session ended');
    return AuthSnapshot(AuthStatus.signedOut);
  });

  Future<List<User>> listUsers({String search = ''}) => _exclusive(() async {
    final db = await database.open();
    return db.transaction((txn) async {
      await _require(txn, Permissions.manageUsers, admin: true);
      final term =
          '%${search.trim().toLowerCase().replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_')}%';
      final memberships = await txn.rawQuery(
        'SELECT m.user_id, t.name FROM team_members m JOIN teams t ON t.id=m.team_id ORDER BY t.name',
      );
      return (await txn.rawQuery(
            "$_userSelect WHERE lower(u.name) LIKE ? ESCAPE '\\' OR u.username LIKE ? ESCAPE '\\' OR u.email LIKE ? ESCAPE '\\' ORDER BY u.name,u.id",
            [term, term, term],
          ))
          .map(
            (row) => User.fromRow({
              ...row,
              'team_names': [
                for (final member in memberships)
                  if (member['user_id'] == row['id']) member['name'] as String,
              ],
            }),
          )
          .toList();
    });
  });

  Future<void> createUser({
    required String fullName,
    required String login,
    required String mail,
    required UserRole role,
    required String password,
    bool active = true,
  }) => _exclusive(() async {
    final db = await database.open();
    await _require(db, Permissions.manageUsers, admin: true);
    final userName = username(login),
        displayName = name(fullName),
        address = email(mail);
    final hash = await passwords.hash(password);
    await db.transaction((txn) async {
      final actor = await _require(txn, Permissions.manageUsers, admin: true);
      await _require(txn, Permissions.manageRoles, admin: true);
      await _unique(txn, userName, address);
      final id = const Uuid().v4();
      await txn.insert('users', {
        'id': id,
        'username': userName,
        'email': address,
        'name': displayName,
        'password_hash': hash,
        'role_id': await _roleId(txn, role),
        'active': active ? 1 : 0,
        'must_change_password': 1,
        'last_login_at': null,
        'created_at': _now,
        'updated_at': _now,
      });
      await _audit(
        txn,
        'user_created',
        id,
        actor: actor.id,
        metadata: {'role': role.code, 'active': active},
      );
    });
    AppLogger.log(LogCategory.db, 'User record created');
  });

  Future<void> updateUser(
    String id, {
    required String fullName,
    required String login,
    required String mail,
    required UserRole role,
    required bool active,
  }) => _exclusive(() async {
    final db = await database.open();
    final userName = username(login),
        displayName = name(fullName),
        address = email(mail);
    await db.transaction((txn) async {
      final actor = await _require(txn, Permissions.manageUsers, admin: true);
      final old = User.fromRow(
        (await txn.rawQuery('$_userSelect WHERE u.id=?', [id])).single,
      );
      if (old.role != role) {
        await _require(txn, Permissions.manageRoles, admin: true);
      }
      if (old.role == UserRole.administrator &&
          old.active &&
          (!active || role != UserRole.administrator)) {
        final count =
            (await txn.rawQuery(
                  "SELECT count(*) AS n FROM users u JOIN roles r ON u.role_id=r.id WHERE r.code=? AND u.active=1",
                  [UserRole.administrator.code],
                )).single['n']
                as int;
        if (count <= 1) throw const AccountFailure(AuthLabels.lastAdmin);
      }
      await _unique(txn, userName, address, except: id);
      await txn.update(
        'users',
        {
          'username': userName,
          'email': address,
          'name': displayName,
          'role_id': await _roleId(txn, role),
          'active': active ? 1 : 0,
          'updated_at': _now,
        },
        where: 'id=?',
        whereArgs: [id],
      );
      await _audit(txn, 'user_updated', id, actor: actor.id);
      if (old.role != role) {
        await _audit(
          txn,
          'role_changed',
          id,
          actor: actor.id,
          metadata: {'old': old.role.code, 'new': role.code},
        );
      }
      if (old.active != active) {
        await _audit(
          txn,
          active ? 'account_activated' : 'account_deactivated',
          id,
          actor: actor.id,
        );
      }
    });
    AppLogger.log(LogCategory.auth, 'User account updated');
  });

  Future<void> resetPassword(
    String id,
    String password,
  ) => _exclusive(() async {
    final db = await database.open();
    final actor = await _require(db, Permissions.manageUsers, admin: true);
    if (actor.id == id) {
      throw const AccountFailure('Use Change password for your own account.');
    }
    final hash = await passwords.hash(password);
    await db.transaction((txn) async {
      final current = await _require(txn, Permissions.manageUsers, admin: true);
      final rows = await txn.query(
        'users',
        columns: ['id'],
        where: 'id=?',
        whereArgs: [id],
      );
      if (rows.isEmpty) throw const AccountFailure(AuthLabels.unexpected);
      await txn.update(
        'users',
        {'password_hash': hash, 'must_change_password': 1, 'updated_at': _now},
        where: 'id=?',
        whereArgs: [id],
      );
      await _audit(txn, 'password_reset', id, actor: current.id);
    });
    AppLogger.log(
      LogCategory.auth,
      'Password reset; change required at next login',
    );
  });

  Future<AuthSnapshot> updateProfile({
    required String fullName,
    required String mail,
  }) => _exclusive(() async {
    final db = await database.open();
    final displayName = name(fullName), address = email(mail);
    await db.transaction((txn) async {
      final actor = await _require(txn, Permissions.editProfile);
      await _unique(txn, actor.username, address, except: actor.id);
      await txn.update(
        'users',
        {'name': displayName, 'email': address, 'updated_at': _now},
        where: 'id=?',
        whereArgs: [actor.id],
      );
      await _audit(txn, 'profile_updated', actor.id, actor: actor.id);
    });
    return _snapshot(db);
  });

  Future<AuthSnapshot> changePassword(String current, String next) =>
      _exclusive(() async {
        final db = await database.open();
        final row = await _sessionRow(db, allowPasswordChange: true);
        if (!await passwords.verify(current, row['password_hash'] as String)) {
          throw const AccountFailure('Current password is incorrect.');
        }
        if (current == next) {
          throw const AccountFailure(
            'Choose a password different from the current one.',
          );
        }
        final hash = await passwords.hash(next);
        await db.transaction((txn) async {
          final fresh = await _sessionRow(txn, allowPasswordChange: true);
          if (fresh['password_hash'] != row['password_hash']) {
            throw const AccountFailure(AuthLabels.sessionExpired);
          }
          await txn.update(
            'users',
            {
              'password_hash': hash,
              'must_change_password': 0,
              'updated_at': _now,
            },
            where: 'id=?',
            whereArgs: [row['id']],
          );
          await _audit(
            txn,
            'password_changed',
            row['id'] as String,
            actor: row['id'] as String,
          );
        });
        _sessionHash = hash;
        _lastActivity = _clock();
        AppLogger.log(LogCategory.success, 'Password changed');
        return _snapshot(db);
      });
}
