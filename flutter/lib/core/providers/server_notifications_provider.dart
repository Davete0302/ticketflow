import 'dart:async';
import 'package:flutter/foundation.dart';
import '../network/api_client.dart';
import '../services/auth_service.dart';
import 'auth_provider.dart';

class ServerNotificationsProvider extends ChangeNotifier {
  ServerNotificationsProvider(this.api, this.auth) {
    api.liveRevision.addListener(_event);
    auth.addListener(_sessionChanged);
    _sessionChanged();
    _poll = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_ready &&
          (_lastCount == null ||
              DateTime.now().difference(_lastCount!).inSeconds >= 50))
        refreshCount();
    });
  }
  final ApiClient api;
  final AuthProvider auth;
  List<Map<String, dynamic>> items = [];
  int unread = 0,
      total = 0,
      page = 0,
      _request = 0,
      _countRequest = 0,
      _authGeneration = -1;
  bool unreadOnly = false;
  Future<void> filter(bool value) async {
    unreadOnly = value;
    _request++;
    items = [];
    _hasLoaded = false;
    _queued = true;
    await load(0);
  }

  bool loading = false,
      working = false,
      _disposed = false,
      _hasLoaded = false,
      _countLoading = false,
      _listLoading = false,
      _queued = false,
      viewing = false;
  String? error;
  Timer? _debounce, _poll;
  DateTime? _lastCount;
  bool get _ready =>
      !_disposed && auth.status == AuthStatus.authenticated && api.hasToken;
  void _sessionChanged() {
    if (!_ready || _authGeneration != auth.generation) {
      _request++;
      _countRequest++;
      items = [];
      unread = 0;
      total = 0;
      page = 0;
      error = null;
      _hasLoaded = false;
      _authGeneration = auth.generation;
      if (_ready) refreshCount();
      notifyListeners();
    }
  }

  void _event() {
    if (!{'notifications', 'access', 'reconnect'}.contains(api.liveResource) ||
        !_ready)
      return;
    if (api.liveResource == 'access') {
      _request++;
      items = [];
      unread = 0;
      notifyListeners();
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      refreshCount();
      if (viewing) {
        if (_listLoading)
          _queued = true;
        else
          load();
      }
    });
  }

  Future<void> refreshCount() async {
    if (!_ready || _countLoading) return;
    _countLoading = true;
    final request = ++_countRequest;
    try {
      final data =
          await api.request('GET', 'notifications/unread-count') as Map;
      if (_ready && request == _countRequest) {
        _lastCount = DateTime.now();
        final next = data['count'] as int;
        if (next != unread) {
          unread = next;
          notifyListeners();
        }
      }
    } catch (_) {
      /* Errors are shown by the opened list. */
    } finally {
      _countLoading = false;
    }
  }

  Future<void> load([int? next]) async {
    if (!_ready) return;
    if (next != null && next != page) {
      page = next;
      _queued = true;
    }
    if (_listLoading) return;
    _listLoading = true;
    _queued = false;
    final snapshot = page, request = ++_request;
    loading = !_hasLoaded;
    error = null;
    if (loading) notifyListeners();
    try {
      final data =
          await api.request(
                'GET',
                'notifications',
                query: {'page': '$snapshot', 'unread': unreadOnly ? '1' : '0'},
              )
              as Map;
      if (_ready && request == _request && snapshot == page) {
        items = (data['notifications'] as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
        total = data['total'] as int;
        _hasLoaded = true;
      }
    } catch (f) {
      if (_ready && request == _request) {
        error = f is ApiFailure
            ? f.message
            : 'Notifications could not be loaded.';
        if (f is ApiFailure && {401, 403, 404}.contains(f.status)) items = [];
      }
    } finally {
      _listLoading = false;
      loading = false;
      if (!_disposed) {
        notifyListeners();
        if (_queued) {
          _queued = false;
          load();
        }
      }
    }
  }

  Future<bool> read(String? id) async {
    if (!_ready || working) return false;
    working = true;
    error = null;
    notifyListeners();
    try {
      await api.request(
        'POST',
        id == null ? 'notifications/read-all' : 'notifications/$id/read',
      );
      final now = DateTime.now().toUtc().toIso8601String();
      var decrement = 0;
      items = items.map((row) {
        if ((id == null || row['id'] == id) && row['read_at'] == null) {
          decrement++;
          return {...row, 'read_at': now};
        }
        return row;
      }).toList();
      unread = id == null ? 0 : (unread - decrement).clamp(0, unread).toInt();
      if (id != null && decrement == 0) await refreshCount();
      return true;
    } catch (f) {
      if (!_disposed)
        error = f is ApiFailure ? f.message : 'Notification update failed.';
      return false;
    } finally {
      working = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _request++;
    _countRequest++;
    _poll?.cancel();
    _debounce?.cancel();
    auth.removeListener(_sessionChanged);
    api.liveRevision.removeListener(_event);
    super.dispose();
  }
}

class ServerSlaPolicyProvider extends ChangeNotifier {
  ServerSlaPolicyProvider(this.api) {
    api.liveRevision.addListener(_event);
  }
  final ApiClient api;
  List<Map<String, dynamic>> policies = [];
  List<Map<String, dynamic>> teams = [];
  bool busy = false, _disposed = false;
  String? error;
  Timer? _timer;
  void _event() {
    if (!{'administration', 'access', 'reconnect'}.contains(api.liveResource))
      return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), () {
      if (!busy) load();
    });
  }

  Future<void> load() async {
    if (_disposed || busy) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      final data = await api.request('GET', 'sla-policies') as Map;
      if (!_disposed) {
        teams = (data['teams'] as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
        policies = (data['policies'] as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
      }
    } catch (_) {
      if (!_disposed) error = 'SLA policies could not be loaded.';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> save(Map<String, dynamic> row) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      final body = {
        for (final key in [
          'name',
          'ticket_type',
          'priority',
          'team_id',
          'active',
          'response_minutes',
          'resolution_minutes',
          'calendar',
          'rules',
        ])
          key: row[key],
      };
      await api.request(
        row['id'] == null ? 'POST' : 'PATCH',
        row['id'] == null ? 'sla-policies' : 'sla-policies/${row['id']}',
        body: body,
      );
      return true;
    } catch (e) {
      if (!_disposed)
        error = e is ApiFailure
            ? e.message
            : 'Policy update rejected. Check targets, active teams and settings permission.';
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    api.liveRevision.removeListener(_event);
    super.dispose();
  }
}
