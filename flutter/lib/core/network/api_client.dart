import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../logging/app_logger.dart';
import '../services/password_service.dart';
import 'connection_settings.dart';

class ApiFailure extends AccountFailure {
  const ApiFailure(super.message, {this.status = 0});
  final int status;
}

/// The only server data source. No SQL credentials, fallback, or body/token logs.
class ApiClient {
  ApiClient(String origin) : origin = ConnectionSettings.validateUrl(origin);
  final Uri origin;
  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20);
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  String? _token;
  final ValueNotifier<int> liveRevision = ValueNotifier(0);
  final ValueNotifier<String> liveStatus = ValueNotifier('REST available');
  final Map<String, Future<dynamic>> _gets = {};
  int _session = 0;
  String liveResource = '';
  int? liveTicketVersion;
  String? liveTicketId;
  VoidCallback? onAccessInvalidated, onTokenCleared;
  void notifyLive(String resource, [String? id, int? version]) {
    liveResource = resource;
    liveTicketId = id;
    liveTicketVersion = version;
    liveRevision.value++;
  }

  String get _key =>
      'ticketflow-api-${sha256.convert(utf8.encode(origin.toString()))}';
  bool get hasToken => _token != null;
  Future<void> restoreToken() async {
    _token = await _storage.read(key: _key);
  }

  Future<void> token(String value) async {
    await _storage.write(key: _key, value: value);
    _token = value;
    _session++;
    _gets.clear();
  }

  Future<void> clearToken() async {
    _token = null;
    _session++;
    _gets.clear();
    onTokenCleared?.call();
    await _storage.delete(key: _key);
  }

  Future<Uint8List> bytes(
    String method,
    String path, {
    Map<String, Object?>? body,
    Map<String, String>? query,
    Uint8List? multipart,
    String? contentType,
    int limit = 2 * 1024 * 1024,
  }) async {
    try {
      return await (() async {
        final relative = Uri.parse(path);
        if (relative.hasScheme || relative.hasAuthority)
          throw const ApiFailure('Invalid API resource.');
        final parameters = {...relative.queryParameters, ...?query};
        final uri = origin.replace(
          path: '/api/v1/${relative.path}',
          queryParameters: parameters.isEmpty ? null : parameters,
        );
        final request = await _http.openUrl(method, uri);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.acceptHeader, 'application/json');
        if (_token != null)
          request.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer $_token',
          );
        if (multipart != null) {
          request.headers.set(HttpHeaders.contentTypeHeader, contentType!);
          request.add(multipart);
        } else if (body != null) {
          request.headers.contentType = ContentType.json;
          request.add(utf8.encode(jsonEncode(body)));
        }
        final response = await request.close();
        AppLogger.log(LogCategory.http, 'API response: ${response.statusCode}');
        final builder = BytesBuilder(copy: false);
        var count = 0;
        await for (final chunk in response) {
          count += chunk.length;
          if (count > limit)
            throw const ApiFailure(
              'The server response exceeded the supported size.',
            );
          builder.add(chunk);
        }
        final data = builder.takeBytes();
        if (response.statusCode >= 300) {
          if (response.statusCode == 401) await clearToken();
          var message = switch (response.statusCode) {
            401 => 'Server session expired. Sign in again.',
            403 => 'Server denied this action or requires a password change.',
            404 => 'Resource unavailable or access denied.',
            409 => 'This record changed. Refresh and try again.',
            422 => 'Check the submitted values.',
            429 =>
              'Request limit reached. Wait before retrying; AI daily quotas may apply.',
            503 =>
              'This feature is disabled or its services are unavailable. Check server AI/automation settings.',
            _ => 'The server could not complete this request.',
          };
          if (response.statusCode == 422) {
            try {
              final errors = (jsonDecode(utf8.decode(data)) as Map)['errors'];
              if (errors is Map) {
                message = errors.values
                    .expand((value) => value is List ? value : <Object>[value])
                    .take(3)
                    .join(' ');
              }
            } catch (_) {}
          }
          throw ApiFailure(message, status: response.statusCode);
        }
        return data;
      })().timeout(const Duration(seconds: 30));
    } on ApiFailure {
      rethrow;
    } on TimeoutException {
      throw const ApiFailure(
        'Server request timed out. Refresh before retrying a write.',
      );
    } on HandshakeException {
      throw const ApiFailure('Server TLS certificate validation failed.');
    } on SocketException {
      throw const ApiFailure(
        'Server unavailable. Local mode was not selected automatically.',
      );
    } on HttpException {
      throw const ApiFailure(
        'Server connection failed. Refresh before retrying a write.',
      );
    }
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, Object?>? body,
    Map<String, String>? query,
  }) async {
    final data = await bytes(method, path, body: body, query: query);
    return data.isEmpty ? null : jsonDecode(utf8.decode(data));
  }

  Future<dynamic> request(
    String method,
    String path, {
    Map<String, Object?>? body,
    Map<String, String>? query,
  }) {
    if (method != 'GET' || body != null) {
      _gets.clear();
      return _request(
        method,
        path,
        body: body,
        query: query,
      ).whenComplete(_gets.clear);
    }
    final key = '$_session:$path:${jsonEncode(query)}';
    final running = _gets[key];
    if (running != null) return running;
    late Future<dynamic> result;
    result = _request(method, path, query: query).whenComplete(() {
      if (identical(_gets[key], result)) _gets.remove(key);
    });
    _gets[key] = result;
    return result;
  }

  Future<void> health() async {
    final response = await request('GET', 'health');
    if (response is! Map ||
        response['application'] != 'ticketflow' ||
        response['api_version'] != 1)
      throw const ApiFailure('This is not a compatible TicketFlow API.');
  }

  void close() => _http.close(force: true);
}
