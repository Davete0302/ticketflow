import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:ticketing_system/core/providers/settings_provider.dart';
import 'package:ticketing_system/core/services/settings_service.dart';

void main() {
  late Directory temporary;
  late File file;
  setUp(() async {
    temporary = await Directory.systemTemp.createTemp(
      'ticketflow-settings-test-',
    );
    file = File('${temporary.path}/preferences.json');
  });
  tearDown(() async => temporary.delete(recursive: true));
  test('defaults persist and replacement saves survive reload', () async {
    final service = SettingsService(file);
    expect((await service.load()).reduceMotion, isFalse);
    expect(await file.exists(), isTrue);
    await service.save(const WorkspaceSettings(reduceMotion: true));
    expect((await service.load()).reduceMotion, isTrue);
    await service.save(const WorkspaceSettings());
    expect((await service.load()).reduceMotion, isFalse);
  });
  test(
    'malformed settings preserved and unsupported server mode rejected',
    () async {
      await file.writeAsString('{broken');
      await expectLater(SettingsService(file).load(), throwsFormatException);
      expect(await file.readAsString(), '{broken');
      expect(
        () => WorkspaceSettings.fromJson({
          'version': 1,
          'database_mode': 'server',
          'reduce_motion': false,
        }),
        throwsFormatException,
      );
    },
  );
  test(
    'failed provider save retains preference and exposes safe error',
    () async {
      final provider = SettingsProvider(
        SettingsService(File('${temporary.path}/missing/preferences.json')),
        const WorkspaceSettings(),
      );
      await provider.setReduceMotion(true);
      expect(provider.reduceMotion, isFalse);
      expect(provider.saving, isFalse);
      expect(provider.error, isNotNull);
      expect(provider.error, isNot(contains(temporary.path)));
      provider.dispose();
    },
  );
}
