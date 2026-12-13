import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import '../constants/auth_constants.dart';
import '../models/user.dart';
import '../services/auth_service.dart';
import '../services/password_service.dart';
import '../storage/database.dart';
import 'api_client.dart';
import 'realtime_client.dart';

class RemoteAuthService extends AuthService {
  RemoteAuthService(AppDatabase database, this.api) : super(database) {
    api.onTokenCleared = realtime.stop;
  }
  final ApiClient api;
  late final RealtimeClient realtime = RealtimeClient(api);
  int _revision = 0;
  bool _working = false, _closed = false;
  DateTime _lastTouch = DateTime.now();
  String? _scope;
  @override
  bool get busy => _working;
  @override
  bool get hasSession => !_closed && api.hasToken;
  @override
  int get generation => _revision;
  Future<AuthSnapshot> _snapshot(Map<String, dynamic> response) async {
    final user = User.fromJson(response['user'] as Map<String, dynamic>),
        scope = jsonEncode([
          response['permissions'],
          response['team_ids'],
          user.roleId,
        ]);
    if (_scope != null && _scope != scope) {
      _revision++;
      realtime.stop();
    }
    _scope = scope;
    if (user.mustChangePassword) {
      realtime.stop();
    } else {
      realtime.start(user.id);
    }
    return AuthSnapshot(
      user.mustChangePassword
          ? AuthStatus.passwordRequired
          : AuthStatus.authenticated,
      user: user,
      permissions: (response['permissions'] as List).cast<String>().toSet(),
    );
  }

  Future<T> _run<T>(Future<T> Function() work) async {
    if (_closed) throw const AccountFailure('Session ended.');
    _working = true;
    try {
      return await work();
    } finally {
      _working = false;
    }
  }

  @override
  Future<AuthSnapshot> initialize() => _run(() async {
    try {
      await api.restoreToken();
      if (!api.hasToken) return const AuthSnapshot(AuthStatus.signedOut);
      return await refreshCurrentUser();
    } catch (_) {
      await api.clearToken();
      rethrow;
    }
  });
  @override
  Future<AuthSnapshot> login(
    String identity,
    String password,
  ) => _run(() async {
    await api.clearToken();
    _scope = null;
    _revision++;
    final response =
        await api.request(
              'POST',
              'login',
              body: {'identity': identity, 'password': password},
            )
            as Map<String, dynamic>;
    try {
      await api.token(response['token'] as String);
    } catch (_) {
      throw const AccountFailure(
        'Secure token storage is unavailable. Server sign-in was not retained.',
      );
    }
    _lastTouch = DateTime.now();
    _revision++;
    return _snapshot(response);
  });
  @override
  Future<AuthSnapshot> refreshCurrentUser() async {
    if (!hasSession) return const AuthSnapshot(AuthStatus.signedOut);
    if (DateTime.now().difference(_lastTouch) > AuthConstants.idleTimeout)
      return logout(reason: 'idle');
    try {
      return await _snapshot(
        await api.request('GET', 'me') as Map<String, dynamic>,
      );
    } on ApiFailure catch (error) {
      if (error.status == 401) {
        _revision++;
        return const AuthSnapshot(AuthStatus.signedOut);
      }
      rethrow;
    }
  }

  @override
  void touch() {
    if (DateTime.now().difference(_lastTouch) < AuthConstants.idleTimeout)
      _lastTouch = DateTime.now();
  }

  @override
  Future<AuthSnapshot> logout({String reason = 'user'}) async {
    try {
      if (api.hasToken) await api.request('POST', 'logout');
    } finally {
      await api.clearToken();
      _revision++;
      _scope = null;
    }
    return const AuthSnapshot(AuthStatus.signedOut);
  }

  @override
  Future<AuthSnapshot> setup({
    required String fullName,
    required String login,
    required String mail,
    required String password,
  }) async => throw const AccountFailure(
    'Server administrators are created with the secure backend bootstrap command.',
  );
  @override
  Future<AuthSnapshot> updateProfile({
    required String fullName,
    required String mail,
  }) async => _snapshot(
    await api.request(
          'PATCH',
          'profile',
          body: {'name': fullName, 'email': mail.isEmpty ? null : mail},
        )
        as Map<String, dynamic>,
  );
  @override
  Future<AuthSnapshot> changePassword(String current, String next) async =>
      _snapshot(
        await api.request(
              'POST',
              'password',
              body: {'current': current, 'password': next},
            )
            as Map<String, dynamic>,
      );
  @override
  Future<List<User>> listUsers({String search = ''}) async {
    final response =
        await api.request('GET', 'users', query: {'search': search}) as Map;
    return (response['data'] as List)
        .map((row) => User.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> createUser({
    required String fullName,
    required String login,
    required String mail,
    required UserRole role,
    required String password,
    bool active = true,
  }) async {
    await api.request(
      'POST',
      'users',
      body: {
        'name': fullName,
        'username': login,
        'email': mail.isEmpty ? null : mail,
        'role': role.code,
        'password': password,
        'active': active,
      },
    );
  }

  @override
  Future<void> updateUser(
    String id, {
    required String fullName,
    required String login,
    required String mail,
    required UserRole role,
    required bool active,
  }) async {
    await api.request(
      'PATCH',
      'users/$id',
      body: {
        'name': fullName,
        'username': login,
        'email': mail.isEmpty ? null : mail,
        'role': role.code,
        'active': active,
      },
    );
  }

  @override
  Future<void> resetPassword(String id, String password) async {
    await api.request(
      'POST',
      'users/$id/password',
      body: {'password': password},
    );
  }

  @override
  Future<T> authorizedTransaction<T>(
    Future<T> Function(Transaction, User, Set<String>) operation,
  ) async => throw const AccountFailure(
    'SQLite operations are unavailable in server mode.',
  );
  @override
  Future<T> administratorMaintenance<T>(
    Future<T> Function(Database, User) operation,
  ) async => throw const AccountFailure(
    'Local maintenance is unavailable in server mode.',
  );
  @override
  void dispose() {
    realtime.stop();
    _closed = true;
    _revision++;
  }

  @override
  Future<void> close() async {
    dispose();
    api.close();
  }
}
