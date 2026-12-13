import 'package:ticketing_system/core/constants/ticket_constants.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ticketing_system/core/providers/auth_provider.dart';
import 'package:ticketing_system/core/services/auth_service.dart';
import 'package:ticketing_system/core/services/password_service.dart';
import 'package:ticketing_system/ui/widgets/auth_gate.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ticketing_system/core/app_initializer.dart';
import 'package:ticketing_system/core/constants/app_labels.dart';
import 'package:ticketing_system/core/services/path_service.dart';
import 'package:ticketing_system/core/services/settings_service.dart';
import 'package:ticketing_system/core/storage/database.dart';
import 'package:ticketing_system/main.dart';
import 'package:ticketing_system/ui/widgets/app_shell.dart';
import 'package:ticketing_system/ui/widgets/app_sidebar.dart';

void main() {
  sqfliteFfiInit();
  late Directory temporary;
  late AppServices services;
  setUp(() async {
    temporary = await Directory.systemTemp.createTemp(
      'ticketflow-widget-test-',
    );
    final paths = AppPaths(temporary.path);
    await Directory(paths.databaseDirectory).create(recursive: true);
    final database = AppDatabase(
      paths.databaseFile,
      factory: databaseFactoryFfi,
    );
    final auth = AuthService(
      database,
      passwords: const PasswordService(rounds: 4),
    );
    await auth.initialize();
    await auth.setup(
      fullName: 'Test Admin',
      login: 'admin',
      mail: '',
      password: 'A long test passphrase!',
    );
    services = AppServices(
      paths: paths,
      settingsService: SettingsService(File(paths.settingsFile)),
      settings: const WorkspaceSettings(),
      database: database,
      auth: auth,
    );
  });
  tearDown(() async {
    await services.close();
    await temporary.delete(recursive: true);
  });

  Future<void> finishTicketLoad(WidgetTester tester) async {
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      if (!services.auth.busy) {
        await tester.pump();
        if (!services.auth.busy) break;
      }
    }
  }

  Future<void> openAuthenticated(WidgetTester tester) async {
    await tester.pumpWidget(TicketFlowApp(services: services));
    final auth = tester
        .element(find.byType(AuthGate).first)
        .read<AuthProvider>();
    await tester.runAsync(() async {
      while (auth.loading) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      await auth.login('admin', 'A long test passphrase!');
    });
    await tester.pumpAndSettle();
  }

  for (final width in [390.0, 800.0, 1280.0]) {
    testWidgets('navigation and bounded back stack at width $width', (
      tester,
    ) async {
      tester.view.reset();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.reset);
      await openAuthenticated(tester);
      expect(find.text(AppLabels.overview), findsOneWidget);
      expect(
        find.byType(NavigationBar),
        width < 600 ? findsOneWidget : findsNothing,
      );
      expect(
        find.byType(NavigationRail),
        width >= 600 && width < 1024 ? findsOneWidget : findsNothing,
      );
      expect(
        find.byType(AppSidebar),
        width >= 1024 ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.text(AppLabels.tickets).last);
      await finishTicketLoad(tester);
      await tester.pumpAndSettle();
      expect(find.text(TicketLabels.newTicket), findsOneWidget);
      await tester.tap(find.text(AppLabels.tickets).last);
      await finishTicketLoad(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppLabels.knowledge).last);
      await tester.pumpAndSettle();
      expect(find.text(AppLabels.knowledgeLater), findsOneWidget);
      final context = tester.element(find.byType(AppShell));
      Navigator.of(context).pop();
      await tester.pumpAndSettle();
      expect(find.text(AppLabels.overview), findsOneWidget);
      expect(
        Navigator.of(tester.element(find.byType(AppShell))).canPop(),
        isFalse,
      );

      await tester.tap(find.text(AppLabels.settings).last);
      await tester.pumpAndSettle();
      expect(find.text(AppLabels.preferences), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets('unknown route has recoverable navigation', (tester) async {
    await openAuthenticated(tester);
    Navigator.of(
      tester.element(find.byType(AppShell)),
    ).pushNamed('/not-a-page');
    await tester.pumpAndSettle();
    expect(find.text(AppLabels.unknownDetail), findsOneWidget);
    await tester.tap(find.text(AppLabels.backDashboard));
    await tester.pumpAndSettle();
    expect(find.text(AppLabels.overview), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('startup failure shows safe message and retry', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(
      TicketFlowBootstrap(
        initialize: () async {
          attempts++;
          throw StateError('technical detail should not be visible');
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(AppLabels.startupFailed), findsOneWidget);
    expect(find.textContaining('technical detail'), findsNothing);
    await tester.tap(find.text(AppLabels.retry));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
