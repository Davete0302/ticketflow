import 'dart:convert';
import 'dart:io';
import '../constants/app_settings.dart';
import '../logging/app_logger.dart';

class WorkspaceSettings {
  const WorkspaceSettings({this.reduceMotion = AppSettings.reduceMotion});
  final bool reduceMotion;
  Map<String, Object?> toJson() => {
    'version': 1,
    'database_mode': AppSettings.databaseMode,
    'reduce_motion': reduceMotion,
  };
  factory WorkspaceSettings.fromJson(Map<String, Object?> json) {
    if (json['version'] != 1 ||
        json['database_mode'] != AppSettings.databaseMode ||
        json['reduce_motion'] is! bool) {
      throw const FormatException('Unsupported or invalid workspace settings');
    }
    return WorkspaceSettings(reduceMotion: json['reduce_motion'] as bool);
  }
}

/// The sole preferences store; SQLite contains schema metadata only.
class SettingsService {
  SettingsService(this.file);
  final File file;
  Future<WorkspaceSettings> load() async {
    AppLogger.log(LogCategory.app, 'Loading workspace preferences');
    if (!await file.exists()) {
      const defaults = WorkspaceSettings();
      await save(defaults);
      return defaults;
    }
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid preferences document');
    }
    return WorkspaceSettings.fromJson(decoded);
  }

  Future<void> save(WorkspaceSettings settings) async {
    // Flush before atomic replacement; never delete current preferences to recover.
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(settings.toJson()), flush: true);
    await temporary.rename(file.path);
    AppLogger.log(LogCategory.success, 'Workspace preferences saved');
  }
}
