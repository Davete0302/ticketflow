import 'package:ticketing_system/core/constants/database_constants.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:ticketing_system/core/app_initializer.dart';
import 'package:ticketing_system/core/app_routes.dart';
import 'package:ticketing_system/core/constants/auth_labels.dart';
import 'package:ticketing_system/core/providers/auth_provider.dart';
import 'package:ticketing_system/core/services/auth_service.dart';
import 'package:ticketing_system/core/services/path_service.dart';
import 'package:ticketing_system/core/services/settings_service.dart';
import 'package:ticketing_system/core/storage/database.dart';
import 'package:ticketing_system/main.dart';
import 'package:ticketing_system/ui/widgets/app_shell.dart';
import 'package:ticketing_system/ui/widgets/auth_gate.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native startup, schema-1 upgrade, setup, login, profile and logout',
    (tester) async {
      final temporary = await Directory.systemTemp.createTemp(
        'ticketflow-native-smoke-',
      );
      final paths = AppPaths(temporary.path);
      await Directory(paths.databaseDirectory).create(recursive: true);
      final first = AppDatabase(paths.databaseFile, version: 1);
      final metadata = await (await first.open()).query('app_metadata');
      await first.close();
      final database = AppDatabase(paths.databaseFile);
      final upgraded = await database.open();
      expect(await upgraded.getVersion(), DatabaseConstants.schemaVersion);
      expect(await upgraded.query('app_metadata'), metadata);
      final services = AppServices(
        paths: paths,
        database: database,
        settingsService: SettingsService(File(paths.settingsFile)),
        settings: const WorkspaceSettings(),
      );
      Future<void> settleAuth(AuthProvider auth) async {
        final deadline = DateTime.now().add(const Duration(seconds: 20));
        while (auth.loading) {
          if (DateTime.now().isAfter(deadline)) {
            fail('Account operation timed out');
          }
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
      }

      const password = 'A native test passphrase!';
      try {
        await tester.pumpWidget(TicketFlowApp(services: services));
        final auth = tester
            .element(find.byType(AuthGate).first)
            .read<AuthProvider>();
        await settleAuth(auth);
        expect(auth.status, AuthStatus.setupRequired);
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), 'Native Test Owner');
        await tester.enterText(fields.at(1), 'native-owner');
        await tester.enterText(fields.at(2), '');
        await tester.enterText(fields.at(3), password);
        await tester.enterText(fields.at(4), password);
        await tester.ensureVisible(
          find.widgetWithText(FilledButton, AuthLabels.setup),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, AuthLabels.setup));
        await settleAuth(auth);
        expect(auth.status, AuthStatus.authenticated);
        expect(find.byType(AppShell), findsOneWidget);
        await auth.logout();
        await tester.pumpAndSettle();
        final loginFields = find.byType(TextFormField);
        await tester.enterText(loginFields.at(0), 'native-owner');
        await tester.enterText(loginFields.at(1), password);
        await tester.tap(find.widgetWithText(FilledButton, AuthLabels.login));
        await settleAuth(auth);
        expect(auth.status, AuthStatus.authenticated);
        Navigator.of(
          tester.element(find.byType(AuthGate).first),
        ).pushNamed(AppRoutes.profile);
        await tester.pumpAndSettle();
        expect(find.text(AuthLabels.profile), findsWidgets);
        await auth.logout();
        await tester.pumpAndSettle();
        expect(auth.currentUser, isNull);
        expect(find.byType(AppShell), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await services.close();
        await temporary.delete(recursive: true);
      }
    },
  );
}
