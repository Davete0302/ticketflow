import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ticketing_system/core/app_initializer.dart';
import 'package:ticketing_system/core/app_routes.dart';
import 'package:ticketing_system/core/constants/auth_constants.dart';
import 'package:ticketing_system/core/constants/auth_labels.dart';
import 'package:ticketing_system/core/providers/auth_provider.dart';
import 'package:ticketing_system/core/services/auth_service.dart';
import 'package:ticketing_system/core/services/password_service.dart';
import 'package:ticketing_system/core/services/path_service.dart';
import 'package:ticketing_system/core/services/settings_service.dart';
import 'package:ticketing_system/core/storage/database.dart';
import 'package:ticketing_system/main.dart';
import 'package:ticketing_system/ui/widgets/auth_gate.dart';
import 'package:ticketing_system/ui/widgets/app_shell.dart';

const password = 'A long widget passphrase!';
void main() {
  sqfliteFfiInit();
  late Directory temporary;
  late AppServices services;
  setUp(() async {
    temporary = await Directory.systemTemp.createTemp(
      'ticketflow-auth-widget-',
    );
    final paths = AppPaths(temporary.path);
    await Directory(paths.databaseDirectory).create(recursive: true);
    final db = AppDatabase(paths.databaseFile, factory: databaseFactoryFfi);
    await db.open();
    services = AppServices(
      paths: paths,
      settingsService: SettingsService(File(paths.settingsFile)),
      settings: const WorkspaceSettings(),
      database: db,
      auth: AuthService(db, passwords: const PasswordService(rounds: 4)),
    );
  });
  tearDown(() async {
    services.auth.dispose();
    await services.close();
    await temporary.delete(recursive: true);
  });
  Future<void> drain(WidgetTester tester) async {
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      if (!services.auth.busy) {
        await tester.pump();
        break;
      }
    }
    await tester.pumpAndSettle();
  }

  Future<AuthProvider> boot(WidgetTester tester) async {
    await tester.pumpWidget(TicketFlowApp(services: services));
    await drain(tester);
    return tester.element(find.byType(AuthGate).first).read<AuthProvider>();
  }

  Future<void> seed(WidgetTester tester, {bool employee = false}) async {
    await tester.runAsync(() async {
      await services.auth.initialize();
      await services.auth.setup(
        fullName: 'Admin',
        login: 'admin',
        mail: '',
        password: password,
      );
      if (employee) {
        await services.auth.createUser(
          fullName: 'Employee',
          login: 'employee',
          mail: '',
          role: UserRole.employee,
          password: password,
        );
      }
    });
  }

  testWidgets('first setup form, logout and direct route login guard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 950);
    addTearDown(tester.view.reset);
    final auth = await boot(tester);
    expect(auth.status, AuthStatus.setupRequired);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Workspace Owner');
    await tester.enterText(fields.at(1), 'owner');
    await tester.enterText(fields.at(2), 'owner@example.test');
    await tester.enterText(fields.at(3), password);
    await tester.enterText(fields.at(4), password);
    await tester.ensureVisible(
      find.widgetWithText(FilledButton, AuthLabels.setup),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, AuthLabels.setup));
      while (auth.loading) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
    });
    await drain(tester);
    expect(find.byType(AppShell), findsOneWidget);
    await tester.runAsync(auth.logout);
    await drain(tester);
    expect(find.widgetWithText(FilledButton, AuthLabels.login), findsOneWidget);
    Navigator.of(
      tester.element(find.byType(AuthGate).first),
    ).pushNamed(AppRoutes.users);
    await drain(tester);
    expect(find.byType(AppShell), findsNothing);
    expect(find.widgetWithText(FilledButton, AuthLabels.login), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'employee Users route denied and forced change cannot be bypassed',
    (tester) async {
      await seed(tester, employee: true);
      final auth = await boot(tester);
      await tester.runAsync(() => auth.login('employee', password));
      await drain(tester);
      expect(auth.passwordChangeRequired, isTrue);
      Navigator.of(
        tester.element(find.byType(AuthGate).first),
      ).pushNamed(AppRoutes.users);
      await drain(tester);
      expect(find.text(AuthLabels.forcePassword), findsOneWidget);
      expect(find.byType(AppShell), findsNothing);
      await tester.runAsync(
        () => auth.changePassword(password, 'A different widget password!'),
      );
      await drain(tester);
      expect(find.byType(AppShell), findsOneWidget);
      Navigator.of(
        tester.element(find.byType(AuthGate).first),
      ).pushNamed(AppRoutes.users);
      await drain(tester);
      expect(find.text(AuthLabels.denied), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  for (final width in [390.0, 1280.0]) {
    testWidgets('admin list, form and profile at width $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1000);
      addTearDown(tester.view.reset);
      await seed(tester);
      final auth = await boot(tester);
      await tester.runAsync(() => auth.login('admin', password));
      await drain(tester);
      Navigator.of(
        tester.element(find.byType(AuthGate).first),
      ).pushNamed(AppRoutes.users);
      await drain(tester);
      expect(find.textContaining('admin'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.tap(
        find.widgetWithText(FilledButton, AuthLabels.createUser),
      );
      await drain(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(AuthLabels.cancel));
      await drain(tester);
      Navigator.of(
        tester.element(find.byType(AuthGate).first),
      ).pushNamedAndRemoveUntil(AppRoutes.profile, (route) => route.isFirst);
      await drain(tester);
      expect(find.text(AuthLabels.profile), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
