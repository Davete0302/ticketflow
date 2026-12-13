import 'package:flutter/foundation.dart';
import '../constants/app_labels.dart';
import '../logging/app_logger.dart';
import '../services/settings_service.dart';

class SettingsProvider extends ChangeNotifier {
  SettingsProvider(this._service, this._settings);
  final SettingsService _service;
  WorkspaceSettings _settings;
  bool _saving = false;
  bool _disposed = false;
  String? _error;
  bool get reduceMotion => _settings.reduceMotion;
  bool get saving => _saving;
  String? get error => _error;
  Future<void> setReduceMotion(bool value) async {
    if (_saving || value == reduceMotion || _disposed) return;
    _saving = true;
    _error = null;
    notifyListeners();
    try {
      final next = WorkspaceSettings(reduceMotion: value);
      await _service.save(next);
      if (!_disposed) _settings = next;
    } catch (error, stack) {
      AppLogger.log(
        LogCategory.error,
        'Preference write failed',
        error: error,
        stack: stack,
      );
      if (!_disposed) _error = AppLabels.settingsFailed;
    } finally {
      _saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
