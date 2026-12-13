import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'api_client.dart';
import '../logging/app_logger.dart';

/// Small Pusher-protocol client using Dart's existing WebSocket support.
/// Authentication remains an HTTPS REST request; bearer tokens never enter URLs.
class RealtimeClient {
  RealtimeClient(this.api);
  final ApiClient api;
  WebSocket? _socket;
  Timer? _retry, _heartbeat, _watchdog, _debounce;
  String? _userId, _channel;
  int _generation = 0, _attempt = 0, _lastMessage = 0;
  final Set<String> _seen = {};
  final Map<String, Map<String, dynamic>> _pending = {};
  String _stage = 'configuration';
  void _diagnostic(String message) =>
      AppLogger.log(LogCategory.info, 'Realtime: $message');
  void start(String userId) {
    if (_userId == userId) return;
    stop();
    _userId = userId;
    unawaited(_connect(_generation));
  }

  Future<void> _connect(int generation) async {
    if (generation != _generation || _userId == null || !api.hasToken) return;
    generation = ++_generation;
    api.liveStatus.value = 'Connecting live updates';
    _stage = 'configuration';
    try {
      final config = await api.request('GET', 'realtime/config') as Map;
      if (generation != _generation) return;
      if (config['enabled'] != true) {
        _diagnostic(
          'disabled or publisher not configured for Reverb; REST available',
        );
        api.liveStatus.value = 'Live disabled · REST available';
        return;
      }
      final host = config['host'] as String,
          secure = config['scheme'] == 'https',
          port = config['port'] as int,
          key = config['key'] as String;
      if (!secure &&
          (api.origin.scheme == 'https' ||
              !{'localhost', '127.0.0.1', '::1'}.contains(host)))
        throw const FormatException('WSS required');
      final uri = Uri(
        scheme: secure ? 'wss' : 'ws',
        host: host,
        port: port,
        path: '/app/$key',
        queryParameters: {
          'protocol': '7',
          'client': 'ticketflow-dart',
          'version': '1.0',
          'flash': 'false',
        },
      );
      _stage = 'handshake';
      _diagnostic(
        'connecting ${secure ? 'WSS' : 'WS'} port $port; key configured=${key.isNotEmpty}',
      );
      final socket = await WebSocket.connect(
        uri.toString(),
        headers: {'Origin': api.origin.toString()},
      ).timeout(const Duration(seconds: 10));
      if (generation != _generation) {
        await socket.close();
        return;
      }
      _channel = config['channel'] as String;
      _stage = 'greeting';
      _diagnostic('WebSocket upgrade accepted');
      _socket = socket;
      _lastMessage = DateTime.now().millisecondsSinceEpoch;
      socket.listen(
        (frame) => _receive(frame, generation),
        onError: (_) => _disconnected(generation),
        onDone: () => _disconnected(generation),
        cancelOnError: true,
      );
      _heartbeat = Timer.periodic(const Duration(seconds: 25), (_) {
        _send({'event': 'pusher:ping', 'data': <String, dynamic>{}});
      });
      _watchdog = Timer.periodic(const Duration(seconds: 20), (_) {
        if (DateTime.now().millisecondsSinceEpoch - _lastMessage > 70000)
          _disconnected(generation);
      });
    } catch (error) {
      _diagnostic('$_stage failed (${error.runtimeType})');
      _disconnected(generation);
    }
  }

  void _receive(dynamic frame, int generation) {
    if (generation != _generation) return;
    _lastMessage = DateTime.now().millisecondsSinceEpoch;
    try {
      if (frame is! String || frame.length > 32768) return;
      final event = jsonDecode(frame) as Map<String, dynamic>,
          name = event['event'];
      final raw = event['data'];
      final data =
          (raw is String ? jsonDecode(raw) : raw) as Map<String, dynamic>? ??
          {};
      if (name == 'pusher:connection_established') {
        unawaited(_authorize(data['socket_id'] as String, generation));
      } else if (name == 'pusher:ping') {
        _send({'event': 'pusher:pong', 'data': <String, dynamic>{}});
      } else if (name == 'pusher_internal:subscription_succeeded') {
        _stage = 'subscribed';
        _diagnostic('authenticated private subscription accepted');
        _attempt = 0;
        api.liveStatus.value = 'Live updates connected';
        api.notifyLive('reconnect');
        api.onAccessInvalidated?.call();
      } else if (name == 'workspace.changed' &&
          event['channel'] == 'private-$_channel') {
        final id = data['event_id'], resource = data['resource'];
        if (id is! String ||
            !{
              'ticket',
              'administration',
              'catalog',
              'access',
              'notifications',
              'knowledge',
              'ai',
            }.contains(resource) ||
            !_seen.add(id))
          return;
        if (_seen.length > 300) _seen.remove(_seen.first);
        _pending['$resource:${data['id'] ?? ''}'] = data;
        _debounce?.cancel();
        _debounce = Timer(const Duration(milliseconds: 350), () {
          final events = _pending.values.toList();
          _pending.clear();
          if (events.any((event) => event['resource'] == 'access')) {
            api.notifyLive('access');
            api.onAccessInvalidated?.call();
          } else {
            for (final event in events) {
              api.notifyLive(
                event['resource'] as String,
                event['id'] as String?,
                event['version'] as int?,
              );
            }
          }
        });
      } else if (name == 'pusher:error') {
        _diagnostic(
          'Pusher rejected $_stage; numeric code=${data['code'] is num ? data['code'] : 'unknown'}',
        );
        _disconnected(generation);
      }
    } catch (_) {
      /* Ignore malformed frames; never log their contents. */
    }
  }

  Future<void> _authorize(String socketId, int generation) async {
    _stage = 'private authorization';
    try {
      final result =
          await api.request(
                'POST',
                'broadcasting/auth',
                body: {
                  'socket_id': socketId,
                  'channel_name': 'private-$_channel',
                },
              )
              as Map;
      if (generation != _generation || !api.hasToken) return;
      _stage = 'subscription';
      _send({
        'event': 'pusher:subscribe',
        'data': {'auth': result['auth'], 'channel': 'private-$_channel'},
      });
    } catch (error) {
      if (generation == _generation) {
        _diagnostic(
          'private authorization failed (${error.runtimeType}${error is ApiFailure ? ', HTTP ${error.status}' : ''}); response omitted',
        );
        api.onAccessInvalidated?.call();
        _disconnected(generation);
      }
    }
  }

  void _send(Map<String, dynamic> message) {
    try {
      _socket?.add(jsonEncode(message));
    } catch (_) {
      _disconnected(_generation);
    }
  }

  void _disconnected(int generation) {
    if (generation != _generation || _userId == null) return;
    _heartbeat?.cancel();
    _watchdog?.cancel();
    final socket = _socket;
    _socket = null;
    unawaited(socket?.close());
    api.liveStatus.value = 'Live reconnecting · REST available';
    _diagnostic('disconnected during $_stage; reconnect scheduled');
    if (_retry?.isActive == true) return;
    final delay = min(30, pow(2, min(_attempt++, 5)).toInt());
    _retry = Timer(
      Duration(seconds: delay),
      () => unawaited(_connect(generation)),
    );
  }

  void stop() {
    _generation++;
    _userId = null;
    _retry?.cancel();
    _heartbeat?.cancel();
    _watchdog?.cancel();
    _debounce?.cancel();
    _pending.clear();
    _seen.clear();
    final socket = _socket;
    _socket = null;
    unawaited(socket?.close());
    api.liveStatus.value = 'REST available';
  }
}
