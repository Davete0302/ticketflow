import 'package:flutter/foundation.dart';
import '../constants/auth_labels.dart';
import '../models/user.dart';
import '../services/auth_service.dart';
import '../services/password_service.dart';
import '../network/remote_auth_service.dart';
import 'dart:async';

class UsersProvider extends ChangeNotifier {
  UsersProvider(this._service) {
    if (_service is RemoteAuthService)
      (_service as RemoteAuthService).api.liveRevision.addListener(
        _liveChanged,
      );
  }
  Timer? _liveTimer;
  void _liveChanged() {
    final api = (_service as RemoteAuthService).api;
    if (!{'administration', 'access', 'reconnect'}.contains(api.liveResource))
      return;
    if (api.liveResource == 'access') {
      clear();
      notifyListeners();
    }
    _liveTimer?.cancel();
    _liveTimer = Timer(const Duration(milliseconds: 350), () {
      if (!loading && !_disposed) load();
    });
  }

  final AuthService _service;
  List<User> _users = [];
  List<User> get users => List.unmodifiable(_users);
  bool loading = false;
  String? error;
  bool _disposed = false;
  Future<bool> execute(Future<void> Function() action) async {
    if (loading || _disposed) return false;
    loading = true;
    error = null;
    notifyListeners();
    var success = false;
    try {
      await action();
      success = true;
    } on AccountFailure catch (failure) {
      error = failure.message;
    } catch (_) {
      error = AuthLabels.unexpected;
    } finally {
      loading = false;
      if (!_disposed) notifyListeners();
    }
    return success;
  }

  Future<void> load([String search = '']) async {
    await execute(() async {
      _users = await _service.listUsers(search: search);
    });
  }

  void clear() {
    _users = [];
    error = null;
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    if (_service is RemoteAuthService)
      (_service as RemoteAuthService).api.liveRevision.removeListener(
        _liveChanged,
      );
    _disposed = true;
    super.dispose();
  }
}
