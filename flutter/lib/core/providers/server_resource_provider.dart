import '../logging/app_logger.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import '../network/api_client.dart';
import '../services/password_service.dart';

class ServerResourceProvider extends ChangeNotifier {
  ServerResourceProvider(this.api, this.path, this.resource) {
    api.liveRevision.addListener(_event);
  }
  final ApiClient api;
  String path;
  final String resource;
  Map<String, dynamic>? data;
  bool loading = false,
      refreshing = false,
      working = false,
      editing = false,
      updatesAvailable = false,
      _disposed = false,
      _queued = false;
  bool _afterMutation = false;
  int _request = 0;
  String? error;
  DateTime? lastLoadedAt;
  Timer? _timer, _aiPoll;
  Future<void>? _flight;
  bool get busy => working || loading || refreshing;
  void _event() {
    final kind = api.liveResource;
    if (resource == 'ai' && path == 'ai/requests') return;
    final relevant =
        kind == 'access' ||
        kind == 'reconnect' ||
        (resource == 'automation' && kind == 'administration') ||
        (resource == 'ai' && kind == 'ai') ||
        (resource == 'knowledge' && kind == 'knowledge') ||
        (resource == 'report' &&
            {'ticket', 'catalog', 'administration'}.contains(kind));
    if (!relevant) return;
    if (kind == 'access') {
      _request++;
      data = null;
      notifyListeners();
    } else if (editing) {
      updatesAvailable = true;
      notifyListeners();
      return;
    }
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), () {
      if (working) {
        updatesAvailable = true;
        return;
      }
      if (_flight != null)
        _queued = true;
      else
        load();
    });
  }

  Future<void> load([String? next]) {
    if (_disposed) return Future.value();
    _timer?.cancel();
    if (next != null && next != path) {
      path = next;
      _queued = true;
    }
    if (_flight != null) {
      if (_afterMutation) {
        _queued = true;
        _afterMutation = false;
      }
      return _flight!;
    }
    _afterMutation = false;
    final future = _load();
    _flight = future;
    return future;
  }

  Future<void> _load() async {
    do {
      _queued = false;
      final snapshot = path, request = ++_request;
      loading = data == null;
      refreshing = true;
      error = null;
      updatesAvailable = false;
      if (loading) notifyListeners();
      try {
        final result = await api.request('GET', snapshot) as Map;
        if (!_disposed && snapshot == path && request == _request) {
          data = Map<String, dynamic>.from(result);
          lastLoadedAt = DateTime.now();
        }
      } on AccountFailure catch (f) {
        if (!_disposed && request == _request) {
          error = f.message;
          if (f is ApiFailure && {401, 403, 404}.contains(f.status))
            data = null;
        }
      } catch (failure, stack) {
        AppLogger.log(
          LogCategory.error,
          'Server resource loading failed',
          error: failure,
          stack: stack,
        );
        if (!_disposed && request == _request)
          error = 'Server data could not be loaded. Try refresh.';
      } finally {
        loading = false;
        refreshing = false;
        if (!_disposed) notifyListeners();
      }
    } while (_queued && !_disposed);
    _flight = null;
    _scheduleAiPoll();
  }

  void _scheduleAiPoll() {
    _aiPoll?.cancel();
    if (_disposed || resource != 'ai' || data == null) return;
    final rows =
        data!['requests'] as List? ?? (data!['id'] != null ? [data] : []);
    if (rows.any(
      (r) =>
          ['pending', 'processing'].contains(r['status']) &&
          DateTime.tryParse('${r['expires_at']}')?.isAfter(DateTime.now()) !=
              false,
    ))
      _aiPoll = Timer(const Duration(seconds: 5), () {
        if (!_disposed) load();
      });
  }

  Future<dynamic> mutate(
    String path,
    String method,
    Map<String, Object?> body,
  ) async {
    if (working || _disposed) return null;
    _request++;
    working = true;
    error = null;
    _timer?.cancel();
    notifyListeners();
    try {
      final result = await api.request(method, path, body: body);
      _afterMutation = true;
      return result ?? <String, dynamic>{};
    } on AccountFailure catch (f) {
      if (!_disposed) error = f.message;
      return null;
    } catch (failure, stack) {
      AppLogger.log(
        LogCategory.error,
        'Server resource update failed',
        error: failure,
        stack: stack,
      );
      if (!_disposed)
        error =
            'The update could not be confirmed. Refresh this resource before retrying to avoid submitting it twice.';
      return null;
    } finally {
      working = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _request++;
    _timer?.cancel();
    _aiPoll?.cancel();
    api.liveRevision.removeListener(_event);
    super.dispose();
  }
}
