import 'diagnostics.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../constants/log_constants.dart';

enum LogCategory {
  app,
  ui,
  nav,
  display,
  http,
  db,
  auth,
  info,
  success,
  warning,
  error,
}

abstract final class AppLogger {
  static bool enabled(LogCategory category) =>
      LogConstants.enableLogs &&
      switch (category) {
        LogCategory.http => LogConstants.enableHttpLogs,
        LogCategory.db => LogConstants.enableDatabaseLogs,
        LogCategory.ui ||
        LogCategory.nav ||
        LogCategory.display => LogConstants.enableUiLogs,
        _ => true,
      };
  static void log(
    LogCategory category,
    String message, {
    Object? error,
    StackTrace? stack,
  }) {
    if (!enabled(category)) return;
    final time = DateTime.now().toIso8601String().substring(11, 23);
    final line =
        '[$time][${category.name.toUpperCase()}] ${Diagnostics.sanitize(message)}';
    final color = switch (category) {
      LogCategory.ui => '36',
      LogCategory.nav => '34',
      LogCategory.display => '35',
      LogCategory.success => '32',
      LogCategory.warning => '33',
      LogCategory.error => '31',
      _ => '0',
    };
    final ansi = LogConstants.enableColors && stdout.supportsAnsiEscapes;
    debugPrint(ansi ? '\x1B[${color}m$line\x1B[0m' : line);
    if (error != null)
      debugPrint('  ${error.runtimeType}: ${Diagnostics.sanitize(error)}');
    if (stack != null) debugPrint(Diagnostics.sanitize(stack));
  }
}
