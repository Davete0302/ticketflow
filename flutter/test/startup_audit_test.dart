import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ticketing_system/main.dart';
import 'package:ticketing_system/core/app_initializer.dart';
import 'package:ticketing_system/core/services/auth_service.dart';
import 'package:ticketing_system/core/logging/diagnostics.dart';
import 'package:ticketing_system/core/services/path_service.dart';
import 'package:ticketing_system/core/services/settings_service.dart';
import 'package:ticketing_system/core/storage/database.dart';

void main() {
  testWidgets(
    'initialization failure has styled diagnostics and retry without claiming storage failure',
    (tester) async {
      await tester.pumpWidget(
        TicketFlowBootstrap(
          initialize: () async =>
              throw StateError('Synthetic initialization failure'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Scaffold), findsOneWidget);
      expect(find.text('Diagnostic Details'), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
      expect(
        find.textContaining('Workspace initialization could not complete'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test('isolated Local Mode initializes and reaches account setup', () async {
    sqfliteFfiInit();
    final temp = await Directory.systemTemp.createTemp(
      'ticketflow-startup-audit-',
    );
    final paths = AppPaths(temp.path);
    await Directory(paths.databaseDirectory).create(recursive: true);
    final db = AppDatabase(paths.databaseFile, factory: databaseFactoryFfi);
    await db.open();
    final services = AppServices(
      paths: paths,
      settingsService: SettingsService(File(paths.settingsFile)),
      settings: const WorkspaceSettings(),
      database: db,
    );
    final snapshot = await services.auth.initialize();
    expect(snapshot.status, AuthStatus.setupRequired);
    await services.close();
    await temp.delete(recursive: true);
  });
  test('diagnostics redact bearer and named secrets', () {
    final safe = Diagnostics.sanitize(
      'Bearer synthetic-token password=synthetic-password token=synthetic-value',
    );
    expect(safe, isNot(contains('synthetic-')));
  });
}
