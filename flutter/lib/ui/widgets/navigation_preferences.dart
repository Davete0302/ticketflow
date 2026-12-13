import 'dart:convert';
import 'dart:io';
import '../../core/app_initializer.dart';
import '../../core/logging/app_logger.dart';

class NavigationPreferences {
  static bool compact = false;
  static String administration = '/users', integrations = '/automation';
  static String? _path;
  static Future<void>? _loading;
  static Future<void> load(AppServices services) {
    final path = '${services.paths.settings}/navigation.json';
    if (_path == path && _loading != null) return _loading!;
    _path = path;
    return _loading = () async {
      try {
        final file = File(path);
        if (await file.exists()) {
          final value = jsonDecode(await file.readAsString()) as Map;
          compact = value['compact'] == true;
          administration = value['administration'] as String? ?? '/users';
          integrations = value['integrations'] as String? ?? '/automation';
        }
      } catch (e, s) {
        AppLogger.log(
          LogCategory.warning,
          'Navigation preferences could not be loaded',
          error: e,
          stack: s,
        );
      }
    }();
  }

  static Future<void> save(AppServices services) async {
    await load(services);
    try {
      await File(_path!).writeAsString(
        jsonEncode({
          'compact': compact,
          'administration': administration,
          'integrations': integrations,
        }),
        flush: true,
      );
    } catch (e, s) {
      AppLogger.log(
        LogCategory.warning,
        'Navigation preferences could not be saved',
        error: e,
        stack: s,
      );
    }
  }

  static const adminRoutes = [
    '/users',
    '/teams',
    '/categories',
    '/sla-policies',
  ];
  static const integrationRoutes = ['/automation', '/ai-settings'];
}
