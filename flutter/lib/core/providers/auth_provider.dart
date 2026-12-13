import 'dart:async';
import 'package:flutter/foundation.dart';
import '../constants/auth_constants.dart';
import '../constants/auth_labels.dart';
import '../models/user.dart';
import '../services/auth_service.dart';
import '../services/password_service.dart';
import '../network/remote_auth_service.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider(this.service) {
    if (service is RemoteAuthService) {
      (service as RemoteAuthService).api.onAccessInvalidated = () =>
          unawaited(refreshCurrentUser());
    }
    _timer = Timer.periodic(AuthConstants.refreshInterval, (_) {
      if (!_busy && !service.busy) unawaited(refreshCurrentUser());
    });
  }
  final AuthService service;
  late final Timer _timer;
  AuthSnapshot _snapshot = const AuthSnapshot(AuthStatus.initializing);
  bool _busy = false, _disposed = false;
  Completer<void>? _finished;
  String? _error;
  int _authorizationRevision = 0;
  int get generation => service.generation + _authorizationRevision;
  User? get currentUser => _snapshot.user;
  AuthStatus get status => _snapshot.status;
  bool get loading => _busy;
  String? get error => _error;
  bool get passwordChangeRequired => status == AuthStatus.passwordRequired;
  bool hasPermission(String code) =>
      status == AuthStatus.authenticated &&
      _snapshot.permissions.contains(code);
  void touch() => service.touch();
  Future<bool> _run(
    Future<AuthSnapshot> Function() operation, {
    bool quiet = false,
  }) async {
    if (_busy || _disposed) return false;
    _busy = true;
    final finished = Completer<void>();
    _finished = finished;
    if (!quiet) {
      _error = null;
      notifyListeners();
    }
    var success = false;
    try {
      final result = await operation();
      if (!_disposed) {
        // Drop cached internal ticket data when an account is demoted or its
        // permissions change, even though the in-memory session remains valid.
        if (_snapshot.user != null &&
            _snapshot.user?.id == result.user?.id &&
            (_snapshot.user?.roleId != result.user?.roleId ||
                !setEquals(_snapshot.permissions, result.permissions))) {
          _authorizationRevision++;
        }
        _snapshot = result;
      }
      success = true;
    } on AccountFailure catch (error) {
      if (!_disposed) {
        _error = error.message;
        if (!service.hasSession &&
            status != AuthStatus.setupRequired &&
            status != AuthStatus.recovery) {
          _snapshot = const AuthSnapshot(AuthStatus.signedOut);
        }
      }
    } catch (_) {
      if (!_disposed) _error = AuthLabels.unexpected;
    } finally {
      _busy = false;
      _finished = null;
      finished.complete();
      if (!_disposed) notifyListeners();
    }
    return success;
  }

  Future<bool> initialize() => _run(service.initialize);
  Future<bool> login(String identity, String password) =>
      _run(() => service.login(identity, password));
  Future<bool> setup({
    required String fullName,
    required String login,
    required String mail,
    required String password,
  }) => _run(
    () => service.setup(
      fullName: fullName,
      login: login,
      mail: mail,
      password: password,
    ),
  );
  Future<bool> logout() async {
    // A background refresh must never silently swallow an explicit logout.
    while (_busy) {
      await _finished?.future;
    }
    return _run(service.logout);
  }

  Future<bool> refreshCurrentUser() =>
      _run(service.refreshCurrentUser, quiet: true);
  Future<bool> changePassword(String current, String next) =>
      _run(() => service.changePassword(current, next));
  Future<bool> updateProfile(String name, String mail) =>
      _run(() => service.updateProfile(fullName: name, mail: mail));
  @override
  void dispose() {
    _disposed = true;
    _timer.cancel();
    service.dispose();
    super.dispose();
  }
}
