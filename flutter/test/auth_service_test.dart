import 'package:ticketing_system/core/constants/database_constants.dart';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ticketing_system/core/constants/auth_constants.dart';
import 'package:ticketing_system/core/constants/auth_labels.dart';
import 'package:ticketing_system/core/services/auth_service.dart';
import 'package:ticketing_system/core/services/password_service.dart';
import 'package:ticketing_system/core/storage/database.dart';
import 'package:ticketing_system/core/storage/migration_backup.dart';
import 'package:ticketing_system/core/storage/migrations/account_migration.dart';

const _password = 'A long test passphrase!';
const _nextPassword = 'Another long passphrase!';
void main() {
  sqfliteFfiInit();
  late Directory temporary;
  late AppDatabase store;
  late AuthService auth;
  late DateTime now;
  Future<void> setupAdmin() async {
    await auth.initialize();
    await auth.setup(
      fullName: 'Administrator',
      login: 'Admin',
      mail: ' ADMIN@example.test ',
      password: _password,
    );
  }

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp(
      'ticketflow-account-test-',
    );
    store = AppDatabase(
      p.join(temporary.path, 'active.db'),
      factory: databaseFactoryFfi,
    );
    now = DateTime.utc(2026, 11, 6, 12);
    auth = AuthService(
      store,
      passwords: const PasswordService(rounds: 4),
      clock: () => now,
    );
  });
  tearDown(() async {
    auth.dispose();
    await store.close();
    await temporary.delete(recursive: true);
  });
  test(
    'schema roles/permissions seed idempotently with UUIDs and normalized uniqueness',
    () async {
      final db = await store.open();
      await seedAccountPermissions(db);
      await seedAccountPermissions(db);
      final roles = await db.query('roles');
      expect(roles.length, 4);
      expect(
        roles.every(
          (row) => RegExp(r'^[0-9a-f-]{36}$').hasMatch(row['id'] as String),
        ),
        isTrue,
      );
      expect(
        (await db.query('permissions')).length,
        Permissions.definitions.length,
      );
      await setupAdmin();
      final row = (await db.query('users')).single;
      expect(row['username'], 'admin');
      expect(row['email'], 'admin@example.test');
      expect(row['password_hash'], isNot(_password));
      expect(
        (await auth.refreshCurrentUser()).user!.toJson().keys,
        isNot(contains('password_hash')),
      );
    },
  );
  test('first admin setup and concurrent/repeated setup protection', () async {
    expect((await auth.initialize()).status, AuthStatus.setupRequired);
    final results = await Future.wait([
      auth
          .setup(
            fullName: 'Owner',
            login: 'owner',
            mail: '',
            password: _password,
          )
          .then((_) => true)
          .catchError((_) => false),
      auth
          .setup(
            fullName: 'Other',
            login: 'other',
            mail: '',
            password: _password,
          )
          .then((_) => true)
          .catchError((_) => false),
    ]);
    expect(results.where((value) => value).length, 1);
    await expectLater(
      auth.setup(
        fullName: 'Other',
        login: 'other',
        mail: '',
        password: _password,
      ),
      throwsA(isA<AccountFailure>()),
    );
    expect((await (await store.open()).query('users')).length, 1);
    expect((await auth.refreshCurrentUser()).status, AuthStatus.authenticated);
  });
  test(
    'bcrypt salts, verification, byte limit and production work factor',
    () async {
      const hasher = PasswordService(rounds: 4);
      final a = await hasher.hash(_password), b = await hasher.hash(_password);
      expect(a, isNot(b));
      expect(await hasher.verify(_password, a), isTrue);
      expect(await hasher.verify('wrong', a), isFalse);
      expect(
        () => PasswordService.validate('🙂' * 20),
        throwsA(isA<AccountFailure>()),
      );
      expect(
        () => PasswordService.validate('short'),
        throwsA(isA<AccountFailure>()),
      );
      expect(const PasswordService().rounds, 12);
    },
  );
  test(
    'generic invalid and inactive login, throttle and fresh restart',
    () async {
      await setupAdmin();
      await auth.createUser(
        fullName: 'Inactive',
        login: 'inactive',
        mail: '',
        role: UserRole.employee,
        password: _password,
        active: false,
      );
      await auth.logout();
      for (final identity in ['missing', 'admin', 'inactive']) {
        try {
          await auth.login(
            identity,
            identity == 'inactive' ? _password : 'wrong',
          );
          fail('Expected denial');
        } on AccountFailure catch (error) {
          expect(error.message, AuthLabels.invalidCredentials);
        }
        expect(auth.hasSession, isFalse);
      }
      await expectLater(
        auth.login('admin', 'wrong'),
        throwsA(isA<AccountFailure>()),
      );
      await expectLater(
        auth.login('admin', 'wrong'),
        throwsA(isA<AccountFailure>()),
      );
      await expectLater(
        auth.login('admin', _password),
        throwsA(isA<AccountFailure>()),
      );
      now = now.add(const Duration(seconds: 31));
      expect(
        (await auth.login('ADMIN@example.test', _password)).status,
        AuthStatus.authenticated,
      );
      final restarted = AuthService(
        store,
        passwords: const PasswordService(rounds: 4),
      );
      expect((await restarted.initialize()).status, AuthStatus.signedOut);
      restarted.dispose();
    },
  );
  test(
    'roles enforce administrator service boundaries and forced change',
    () async {
      await setupAdmin();
      await auth.createUser(
        fullName: 'Employee',
        login: 'employee',
        mail: '',
        role: UserRole.employee,
        password: _password,
      );
      await auth.logout();
      expect(
        (await auth.login('employee', _password)).status,
        AuthStatus.passwordRequired,
      );
      await expectLater(auth.listUsers(), throwsA(isA<AccountFailure>()));
      await expectLater(
        auth.updateProfile(fullName: 'Bypass', mail: ''),
        throwsA(isA<AccountFailure>()),
      );
      final changed = await auth.changePassword(_password, _nextPassword);
      expect(changed.status, AuthStatus.authenticated);
      expect(changed.permissions, contains(Permissions.createInternal));
      expect(changed.permissions, isNot(contains(Permissions.manageUsers)));
      await expectLater(
        auth.createUser(
          fullName: 'Escalation',
          login: 'escalation',
          mail: '',
          role: UserRole.administrator,
          password: _password,
        ),
        throwsA(isA<AccountFailure>()),
      );
      await expectLater(auth.listUsers(), throwsA(isA<AccountFailure>()));
    },
  );
  test('last active administrator cannot be demoted or deactivated', () async {
    await setupAdmin();
    final admin = (await auth.refreshCurrentUser()).user!;
    for (final role in [UserRole.employee, UserRole.administrator]) {
      await expectLater(
        auth.updateUser(
          admin.id,
          fullName: admin.name,
          login: admin.username,
          mail: admin.email ?? '',
          role: role,
          active: role != UserRole.administrator,
        ),
        throwsA(
          predicate(
            (error) =>
                error is AccountFailure &&
                error.message == AuthLabels.lastAdmin,
          ),
        ),
      );
    }
    expect((await auth.refreshCurrentUser()).user!.active, isTrue);
  });
  test(
    'user create/edit/unique email, profile updates and password reset',
    () async {
      await setupAdmin();
      await auth.createUser(
        fullName: 'Agent',
        login: 'agent',
        mail: 'agent@example.test',
        role: UserRole.supportAgent,
        password: _password,
      );
      final agent = (await auth.listUsers(search: 'agent')).single;
      await auth.updateUser(
        agent.id,
        fullName: 'Updated Agent',
        login: 'agent',
        mail: '',
        role: UserRole.customer,
        active: true,
      );
      expect(
        (await auth.listUsers(search: 'updated')).single.role,
        UserRole.customer,
      );
      await expectLater(
        auth.createUser(
          fullName: 'Duplicate',
          login: 'AGENT',
          mail: '',
          role: UserRole.employee,
          password: _password,
        ),
        throwsA(isA<AccountFailure>()),
      );
      await expectLater(
        auth.createUser(
          fullName: 'Duplicate',
          login: 'duplicate',
          mail: 'ADMIN@example.test',
          role: UserRole.employee,
          password: _password,
        ),
        throwsA(isA<AccountFailure>()),
      );
      await auth.resetPassword(agent.id, _nextPassword);
      await auth.logout();
      await expectLater(
        auth.login('agent', _password),
        throwsA(isA<AccountFailure>()),
      );
      expect(
        (await auth.login('agent', _nextPassword)).status,
        AuthStatus.passwordRequired,
      );
      await auth.changePassword(_nextPassword, _password);
      final profile = await auth.updateProfile(
        fullName: 'My new name',
        mail: ' my-new@example.test ',
      );
      expect(profile.user!.name, 'My new name');
      expect(profile.user!.email, 'my-new@example.test');
      expect(profile.permissions, contains(Permissions.createCustomer));
      await auth.logout();
      expect(auth.hasSession, isFalse);
      await expectLater(
        auth.updateProfile(fullName: 'No session', mail: ''),
        throwsA(isA<AccountFailure>()),
      );
    },
  );
  test(
    'current password required and password/audit transaction rollback',
    () async {
      await setupAdmin();
      final db = await store.open();
      await expectLater(
        auth.changePassword('wrong', _nextPassword),
        throwsA(isA<AccountFailure>()),
      );
      final before = (await db.query('users')).single['password_hash'];
      await db.execute(
        "CREATE TRIGGER reject_password_audit BEFORE INSERT ON security_audit WHEN NEW.action='password_changed' BEGIN SELECT RAISE(ABORT,'test audit failure'); END",
      );
      await expectLater(
        auth.changePassword(_password, _nextPassword),
        throwsA(isA<AccountFailure>()),
      );
      expect((await db.query('users')).single['password_hash'], before);
      expect(
        (await auth.refreshCurrentUser()).status,
        AuthStatus.authenticated,
      );
    },
  );
  test(
    'account audit is secret-free append-only and atomic with user writes',
    () async {
      await setupAdmin();
      final db = await store.open();
      await db.execute(
        "CREATE TRIGGER reject_create_audit BEFORE INSERT ON security_audit WHEN NEW.action='user_created' BEGIN SELECT RAISE(ABORT,'test audit failure'); END",
      );
      await expectLater(
        auth.createUser(
          fullName: 'Rollback',
          login: 'rollback',
          mail: '',
          role: UserRole.employee,
          password: _password,
        ),
        throwsA(isA<AccountFailure>()),
      );
      expect(
        await db.query('users', where: 'username=?', whereArgs: ['rollback']),
        isEmpty,
      );
      await db.execute('DROP TRIGGER reject_create_audit');
      await auth.logout();
      await auth.login('admin', _password);
      await auth.changePassword(_password, _nextPassword);
      final audit = await db.query('security_audit');
      expect(
        audit.map((row) => row['action']),
        containsAll([
          'initial_admin_created',
          'login',
          'logout',
          'password_changed',
        ]),
      );
      expect(audit.toString(), isNot(contains(_password)));
      expect(audit.toString(), isNot(contains('password_hash')));
      await expectLater(
        db.update('security_audit', {'action': 'tampered'}),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(
        db.delete('security_audit'),
        throwsA(isA<DatabaseException>()),
      );
    },
  );
  test(
    'idle lock, external deactivation/reset and inconsistent-admin recovery',
    () async {
      await setupAdmin();
      now = now.add(const Duration(minutes: 16));
      auth.touch();
      expect((await auth.refreshCurrentUser()).status, AuthStatus.signedOut);
      await auth.login('admin', _password);
      final db = await store.open();
      await db.update('users', {'active': 0});
      expect((await auth.refreshCurrentUser()).status, AuthStatus.recovery);
      await expectLater(
        auth.setup(
          fullName: 'Bypass',
          login: 'bypass',
          mail: '',
          password: _password,
        ),
        throwsA(isA<AccountFailure>()),
      );
    },
  );
  test(
    'backup failure aborts upgrade with source schema/data intact',
    () async {
      await store.close();
      final old = AppDatabase(
        p.join(temporary.path, 'old.db'),
        factory: databaseFactoryFfi,
        version: 1,
      );
      final original = await (await old.open()).query('app_metadata');
      await old.close();
      final obstruction = File(p.join(temporary.path, 'not-a-directory'));
      await obstruction.writeAsString('keep');
      final upgrade = AppDatabase(
        old.path,
        factory: databaseFactoryFfi,
        backup: MigrationBackup(directory: obstruction.path),
      );
      await expectLater(upgrade.open(), throwsA(anything));
      final preserved = await old.open();
      expect(await preserved.getVersion(), 1);
      expect(await preserved.query('app_metadata'), original);
      await old.close();
    },
  );
  test(
    'upgrade snapshot includes committed WAL data and old schema, keeps backups',
    () async {
      await store.close();
      final path = p.join(temporary.path, 'old.db');
      final old = AppDatabase(path, factory: databaseFactoryFfi, version: 1);
      final db = await old.open();
      await db.rawQuery('PRAGMA journal_mode=WAL');
      await db.insert('app_metadata', {
        'key': 'wal-proof',
        'value': 'preserve',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      // A second independent connection snapshots committed WAL while old is open.
      final backup = MigrationBackup(
        directory: p.join(temporary.path, 'snapshots'),
      );
      final raw = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      final snapshotPath = await backup.create(
        raw,
        databaseFactoryFfi,
        path,
        1,
      );
      await raw.close();
      await old.close();
      final upgraded = AppDatabase(
        path,
        factory: databaseFactoryFfi,
        backup: backup,
      );
      expect(
        await (await upgraded.open()).getVersion(),
        DatabaseConstants.schemaVersion,
      );
      await upgraded.close();
      final snapshot = await databaseFactoryFfi.openDatabase(
        snapshotPath,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      expect(await snapshot.getVersion(), 1);
      expect(
        (await snapshot.query(
          'app_metadata',
          where: 'key=?',
          whereArgs: ['wal-proof'],
        )).single['value'],
        'preserve',
      );
      await snapshot.close();
      expect(
        (await Directory(
          p.join(temporary.path, 'snapshots'),
        ).list().toList()).length,
        2,
      );
    },
  );
  test(
    'external reset/deactivation invalidates session and stored permissions are enforced',
    () async {
      await setupAdmin();
      await auth.createUser(
        fullName: 'Employee',
        login: 'employee',
        mail: '',
        role: UserRole.employee,
        password: _password,
      );
      final employee = (await auth.listUsers(search: 'employee')).single;
      final session = AuthService(
        store,
        passwords: const PasswordService(rounds: 4),
        clock: () => now,
      );
      try {
        await session.initialize();
        await session.login('employee', _password);
        await session.changePassword(_password, _nextPassword);
        await auth.resetPassword(employee.id, _password);
        expect(
          (await session.refreshCurrentUser()).status,
          AuthStatus.signedOut,
        );
        expect(session.hasSession, isFalse);
        expect(
          (await session.login('employee', _password)).status,
          AuthStatus.passwordRequired,
        );
        await session.changePassword(_password, _nextPassword);
        final db = await store.open();
        final permission = (await db.query(
          'permissions',
          where: 'code=?',
          whereArgs: [Permissions.editProfile],
        )).single['id'];
        await db.delete(
          'role_permissions',
          where: 'role_id=? AND permission_id=?',
          whereArgs: [employee.roleId, permission],
        );
        await expectLater(
          session.updateProfile(fullName: 'Forbidden', mail: ''),
          throwsA(isA<AccountFailure>()),
        );
        await auth.updateUser(
          employee.id,
          fullName: employee.name,
          login: employee.username,
          mail: '',
          role: employee.role,
          active: false,
        );
        expect(
          (await session.refreshCurrentUser()).status,
          AuthStatus.signedOut,
        );
        expect(session.hasSession, isFalse);
        final audit = await db.query(
          'security_audit',
          where: 'target_user_id=?',
          whereArgs: [employee.id],
        );
        expect(
          audit.map((row) => row['action']),
          containsAll(['password_reset', 'account_deactivated']),
        );
      } finally {
        session.dispose();
      }
    },
  );
}
