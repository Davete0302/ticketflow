import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;

enum WorkspaceMode { local, server }

class ConnectionSettings {
  const ConnectionSettings({
    this.mode = WorkspaceMode.local,
    this.serverUrl = '',
  });
  final WorkspaceMode mode;
  final String serverUrl;
  static Uri validateUrl(String input) {
    final url = Uri.parse(input.trim());
    if (!url.hasAuthority ||
        url.userInfo.isNotEmpty ||
        url.hasQuery ||
        url.hasFragment ||
        !{'', '/'}.contains(url.path))
      throw const FormatException(
        'Use a server origin such as https://helpdesk.example.com.',
      );
    if (url.scheme != 'https' &&
        !(url.scheme == 'http' &&
            {'localhost', '127.0.0.1', '[::1]', '::1'}.contains(url.host)))
      throw const FormatException(
        'HTTPS is required except for localhost development.',
      );
    return url.replace(path: '');
  }

  Map<String, Object?> toJson() => {
    'version': 1,
    'mode': mode.name,
    'server_url': serverUrl,
  };
  static Future<ConnectionSettings> load(String root) async {
    final file = File(p.join(root, 'settings', 'connection.json'));
    if (!await file.exists()) return const ConnectionSettings();
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    if (json['version'] != 1)
      throw const FormatException('Unsupported connection settings.');
    final settings = ConnectionSettings(
      mode: WorkspaceMode.values.byName(json['mode'] as String),
      serverUrl: json['server_url'] as String,
    );
    if (settings.mode == WorkspaceMode.server) validateUrl(settings.serverUrl);
    return settings;
  }

  Future<void> save(String root) async {
    final file = File(p.join(root, 'settings', 'connection.json')),
        temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(toJson()), flush: true);
    await temporary.rename(file.path);
  }
}
