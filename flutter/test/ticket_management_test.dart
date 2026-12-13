import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ticketing_system/core/app_routes.dart';
import 'package:ticketing_system/core/app_initializer.dart';
import 'package:ticketing_system/core/providers/auth_provider.dart';
import 'package:ticketing_system/core/services/path_service.dart';
import 'package:ticketing_system/core/services/settings_service.dart';
import 'package:ticketing_system/ui/screens/auth/sign_in_screen.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ticketing_system/core/constants/app_constants.dart';
import 'package:ticketing_system/core/constants/auth_constants.dart';
import 'package:ticketing_system/core/constants/ticket_constants.dart';
import 'package:ticketing_system/core/models/ticket.dart';
import 'package:ticketing_system/core/services/auth_service.dart';
import 'package:ticketing_system/core/services/attachment_service.dart';
import 'package:ticketing_system/core/services/password_service.dart';
import 'package:ticketing_system/core/services/ticket_service.dart';
import 'package:ticketing_system/core/storage/database.dart';

const password = 'A test ticket passphrase!';
void main() {
  sqfliteFfiInit();
  late Directory temp;
  late AppDatabase storage;
  late AuthService auth;
  late TicketService service;
  late AttachmentService files;
  late DateTime now;
  final sessions = <AuthService>[];
  Future<void> signIn(String user) async {
    await auth.logout();
    await auth.login(user, password);
    if ((await auth.refreshCurrentUser()).status ==
        AuthStatus.passwordRequired) {
      await auth.changePassword(password, 'Changed test ticket passphrase!');
    }
  }

  Future<Ticket> create({
    String title = 'Printer unavailable',
    String? requester,
  }) async {
    final options = await service.options();
    final category = options.categories.firstWhere(
      (value) => value.type == 'internal_it',
    );
    return service.create(
      title: title,
      description: 'Please check the printer.',
      type: TicketType.internalIt,
      categoryId: category.id,
      requesterId: requester,
    );
  }

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ticketflow-phase3-');
    storage = AppDatabase(
      p.join(temp.path, 'database', 'ticketflow.db'),
      factory: databaseFactoryFfi,
    );
    await Directory(p.dirname(storage.path)).create(recursive: true);
    now = DateTime.utc(2026, 11, 6, 8);
    auth = AuthService(storage, passwords: const PasswordService(rounds: 4));
    await auth.initialize();
    await auth.setup(
      fullName: 'Owner',
      login: 'owner',
      mail: '',
      password: password,
    );
    for (final entry in {
      'employee': UserRole.employee,
      'other': UserRole.employee,
      'customer': UserRole.customer,
      'agent': UserRole.supportAgent,
    }.entries) {
      await auth.createUser(
        fullName: entry.key,
        login: entry.key,
        mail: '',
        role: entry.value,
        password: password,
      );
    }
    service = TicketService(auth, clock: () => now);
    files = AttachmentService(service, p.join(temp.path, 'attachments'));
  });
  tearDown(() async {
    for (final session in sessions) {
      session.dispose();
    }
    sessions.clear();
    auth.dispose();
    await storage.close();
    await temp.delete(recursive: true);
  });
  test(
    'schema 2 upgrade preserves accounts/audit/metadata and validates a version-2 snapshot',
    () async {
      final oldPath = p.join(temp.path, 'upgrade', 'old.db');
      await Directory(p.dirname(oldPath)).create(recursive: true);
      final old = AppDatabase(oldPath, factory: databaseFactoryFfi, version: 2);
      final account = AuthService(
        old,
        passwords: const PasswordService(rounds: 4),
      );
      await account.initialize();
      await account.setup(
        fullName: 'Preserved',
        login: 'preserved',
        mail: '',
        password: password,
      );
      final beforeUsers = await (await old.open()).query('users'),
          beforeAudit = await (await old.open()).query('security_audit');
      account.dispose();
      await old.close();
      final upgraded = AppDatabase(oldPath, factory: databaseFactoryFfi);
      final db = await upgraded.open();
      expect(await db.getVersion(), 3);
      expect(await db.query('users'), beforeUsers);
      expect(await db.query('security_audit'), beforeAudit);
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      expect((await db.query('categories')).length, 8);
      final backup =
          (await Directory(
                p.join(p.dirname(oldPath), 'backups'),
              ).list().toList()).single
              as File;
      final snapshot = await databaseFactoryFfi.openDatabase(
        backup.path,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      expect(await snapshot.getVersion(), 2);
      expect(await snapshot.query('users'), beforeUsers);
      await snapshot.close();
      await upgraded.close();
    },
  );
  test(
    'transactional references, audit rollback, version conflict and no reuse after cancellation',
    () async {
      final created = await Future.wait(
        List.generate(6, (i) => create(title: 'Ticket $i')),
      );
      expect(created.map((ticket) => ticket.reference).toSet().length, 6);
      expect(created.first.reference, 'TCK-L-000001');
      final ticket = created.first;
      await service.edit(
        ticket.id,
        ticket.version,
        title: 'Updated',
        description: ticket.description,
        categoryId: ticket.categoryId,
        priority: TicketPriority.high,
      );
      await expectLater(
        service.edit(
          ticket.id,
          ticket.version,
          title: 'Lost update',
          description: ticket.description,
          categoryId: ticket.categoryId,
          priority: ticket.priority,
        ),
        throwsA(predicate((error) => error is TicketFailure && error.conflict)),
      );
      expect((await service.detail(ticket.id)).ticket.title, 'Updated');
      final db = await storage.open();
      await db.execute(
        "CREATE TRIGGER reject_ticket_activity BEFORE INSERT ON ticket_activity WHEN NEW.action='created' BEGIN SELECT RAISE(ABORT,'test rollback'); END",
      );
      await expectLater(
        create(title: 'Rollback'),
        throwsA(isA<AccountFailure>()),
      );
      expect((await service.list(const TicketQuery())).total, 6);
      await db.execute('DROP TRIGGER reject_ticket_activity');
      final next = await create();
      expect(next.reference, 'TCK-L-000007');
      await service.transition(
        next.id,
        next.version,
        TicketStatus.cancelled,
        reason: 'Duplicate',
      );
      expect((await create()).reference, 'TCK-L-000008');
      await expectLater(
        db.delete('ticket_activity'),
        throwsA(isA<DatabaseException>()),
      );
    },
  );
  test(
    'record scope, requester spoofing, internal notes/files and team assignment are enforced',
    () async {
      final people = await auth.listUsers();
      final employee = people.firstWhere((user) => user.username == 'employee'),
          agent = people.firstWhere((user) => user.username == 'agent');
      final ticket = await create(requester: employee.id);
      await service.reply(
        ticket.id,
        ticket.version,
        'Staff-only context',
        internal: true,
      );
      var detail = await service.detail(ticket.id);
      final input = AttachmentInput(
        'private.txt',
        () => Stream.value(utf8.encode('private contents')),
      );
      await files.add(ticket.id, detail.ticket.version, [
        input,
      ], internal: true);
      detail = await service.detail(ticket.id);
      final internalFile = detail.attachments.single.id;
      await expectLater(
        service.assign(
          ticket.id,
          detail.ticket.version,
          teamId: ticket.teamId,
          assigneeId: agent.id,
        ),
        throwsA(isA<AccountFailure>()),
      );
      final outsider = AuthService(
        storage,
        passwords: const PasswordService(rounds: 4),
      );
      sessions.add(outsider);
      await outsider.initialize();
      await outsider.login('agent', password);
      await outsider.changePassword(
        password,
        'Changed test ticket passphrase!',
      );
      await expectLater(
        TicketService(outsider).create(
          title: 'Out-of-scope creation',
          description: 'Should be rejected',
          type: TicketType.internalIt,
          categoryId: ticket.categoryId,
          requesterId: employee.id,
          assigneeId: people
              .firstWhere((user) => user.role == UserRole.administrator)
              .id,
        ),
        throwsA(isA<AccountFailure>()),
      );
      await service.assign(
        ticket.id,
        detail.ticket.version,
        teamId: ticket.teamId,
        assigneeId: agent.id,
        addToTeam: true,
      );
      await signIn('employee');
      detail = await service.detail(ticket.id);
      expect(detail.comments, isEmpty);
      expect(detail.attachments, isEmpty);
      expect(
        detail.activity.any((event) => event.visibility == 'internal'),
        isFalse,
      );
      await expectLater(
        files.open(internalFile),
        throwsA(isA<AccountFailure>()),
      );
      await expectLater(
        create(requester: agent.id),
        throwsA(isA<AccountFailure>()),
      );
      await expectLater(
        service.reply(
          ticket.id,
          detail.ticket.version,
          'Injected note',
          internal: true,
        ),
        throwsA(isA<AccountFailure>()),
      );
      await signIn('other');
      expect((await service.list(const TicketQuery())).total, 0);
      await expectLater(
        service.detail(ticket.id),
        throwsA(isA<AccountFailure>()),
      );
    },
  );
  test(
    'lifecycle preserves response/resolution/reopen cycles and requester reply resumes Pending',
    () async {
      final employee = (await auth.listUsers()).firstWhere(
        (user) => user.username == 'employee',
      );
      var ticket = await create(requester: employee.id);
      await service.transition(
        ticket.id,
        ticket.version,
        TicketStatus.inProgress,
      );
      ticket = (await service.detail(ticket.id)).ticket;
      await service.transition(
        ticket.id,
        ticket.version,
        TicketStatus.pending,
        reason: 'Please confirm',
        awaitingRequester: true,
      );
      await signIn('employee');
      ticket = (await service.detail(ticket.id)).ticket;
      await service.reply(ticket.id, ticket.version, 'Confirmed');
      expect(
        (await service.detail(ticket.id)).ticket.status,
        TicketStatus.inProgress,
      );
      // A separate administrator session is still subject to live service authorization.
      final owner = AuthService(
        storage,
        passwords: const PasswordService(rounds: 4),
      );
      sessions.add(owner);
      await owner.initialize();
      await owner.login('owner', password);
      final staff = TicketService(owner, clock: () => now);
      ticket = (await staff.detail(ticket.id)).ticket;
      await staff.reply(ticket.id, ticket.version, 'We are investigating');
      ticket = (await staff.detail(ticket.id)).ticket;
      await staff.transition(
        ticket.id,
        ticket.version,
        TicketStatus.resolved,
        reason: 'Driver repaired',
      );
      ticket = (await service.detail(ticket.id)).ticket;
      now = now.add(const Duration(days: 1));
      await service.transition(
        ticket.id,
        ticket.version,
        TicketStatus.open,
        reason: 'Issue returned',
      );
      final db = await storage.open();
      expect(
        (await db.query(
          'ticket_sla',
          where: 'ticket_id=?',
          whereArgs: [ticket.id],
        )).single['first_response_at'],
        isNotNull,
      );
      expect(
        (await db.query(
          'sla_cycles',
          where: 'ticket_id=?',
          whereArgs: [ticket.id],
        )).length,
        2,
      );
      expect(
        (await db.query(
          'sla_pauses',
          where: 'ticket_id=?',
          whereArgs: [ticket.id],
        )).single['ended_at'],
        isNotNull,
      );
      ticket = (await staff.detail(ticket.id)).ticket;
      await staff.transition(
        ticket.id,
        ticket.version,
        TicketStatus.resolved,
        reason: 'Confirmed repair',
      );
      ticket = (await service.detail(ticket.id)).ticket;
      now = now.add(const Duration(days: 8));
      await expectLater(
        service.transition(
          ticket.id,
          ticket.version,
          TicketStatus.open,
          reason: 'Too late',
        ),
        throwsA(isA<AccountFailure>()),
      );
    },
  );
  test(
    'attachment validation, staging failure compensation and content integrity metadata',
    () async {
      final ticket = await create();
      final before = (await service.detail(ticket.id)).ticket.version;
      await expectLater(
        files.add(ticket.id, before, [
          AttachmentInput(
            'fake.png',
            () => Stream.value(utf8.encode('not a PNG')),
          ),
        ]),
        throwsA(isA<AccountFailure>()),
      );
      expect((await service.detail(ticket.id)).attachments, isEmpty);
      await files.add(ticket.id, before, [
        AttachmentInput(
          '../../safe.txt',
          () => Stream.value(utf8.encode('safe text')),
        ),
      ]);
      final detail = await service.detail(ticket.id);
      expect(detail.attachments.single.name, 'safe.txt');
      final db = await storage.open();
      final row = (await db.query('attachments')).single;
      expect(row['state'], 'ready');
      expect((row['sha256'] as String).length, 64);
      expect(row['storage_key'], isNot(contains('..')));
      // Force metadata publication failure after file promotion: nothing broken becomes visible.
      await db.execute(
        "CREATE TRIGGER reject_attachment_activity BEFORE INSERT ON ticket_activity WHEN NEW.action='attachment_added' BEGIN SELECT RAISE(ABORT,'test publish failure'); END",
      );
      await expectLater(
        files.add(ticket.id, detail.ticket.version, [
          AttachmentInput(
            'failed.txt',
            () => Stream.value(utf8.encode('not published')),
          ),
        ]),
        throwsA(isA<AccountFailure>()),
      );
      expect((await service.detail(ticket.id)).attachments.length, 1);
      expect(
        (await db.query(
          'attachments',
          where: 'state=?',
          whereArgs: ['failed'],
        )).length,
        1,
      );
    },
  );
  testWidgets('direct ticket detail navigation requires authentication', (
    tester,
  ) async {
    final ticket = await tester.runAsync(() => create());
    final provider = AuthProvider(auth);
    await tester.runAsync(provider.initialize);
    final paths = AppPaths(temp.path);
    final services = AppServices(
      paths: paths,
      settingsService: SettingsService(File(paths.settingsFile)),
      settings: const WorkspaceSettings(),
      database: storage,
      auth: auth,
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppServices>.value(value: services),
          ChangeNotifierProvider<AuthProvider>.value(value: provider),
        ],
        child: MaterialApp(
          onGenerateInitialRoutes: (_) => [
            AppRoutes.generate(RouteSettings(name: '/tickets/${ticket!.id}')),
          ],
          onGenerateRoute: AppRoutes.generate,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text(ticket!.title), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });
}
