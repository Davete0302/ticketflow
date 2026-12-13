import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';
import 'package:ticketing_system/core/constants/app_constants.dart';
import 'package:ticketing_system/core/constants/auth_constants.dart';
import 'package:ticketing_system/core/constants/ticket_constants.dart';
import 'package:ticketing_system/core/models/ticket.dart';
import 'package:ticketing_system/core/services/administration_service.dart';
import 'package:ticketing_system/core/services/attachment_maintenance_service.dart';
import 'package:ticketing_system/core/services/attachment_service.dart';
import 'package:ticketing_system/core/services/auth_service.dart';
import 'package:ticketing_system/core/services/backup_service.dart';
import 'package:ticketing_system/core/services/password_service.dart';
import 'package:ticketing_system/core/services/path_service.dart';
import 'package:ticketing_system/core/services/report_service.dart';
import 'package:ticketing_system/core/services/storage_policy.dart';
import 'package:ticketing_system/core/services/ticket_service.dart';
import 'package:ticketing_system/core/storage/database.dart';
import 'package:ticketing_system/core/storage/workspace_location.dart';

const password = 'Phase four test passphrase!';
void main() {
  sqfliteFfiInit();
  late Directory temp;
  late AppPaths paths;
  late AppDatabase storage;
  late AuthService auth;
  late TicketService tickets;
  late AttachmentService files;
  late AdministrationService admin;
  late BackupService backups;
  late Database db;
  final sessions = <AuthService>[];
  final now = DateTime.utc(2026, 11, 6, 8);
  final ids = <String, String>{};
  final range = ReportFilter.days(
    DateTime(2026, 11, 1),
    DateTime(2026, 11, 30),
  );
  Future<AuthService> session(String username) async {
    final service = AuthService(
      storage,
      passwords: const PasswordService(rounds: 4),
      clock: () => now,
    );
    sessions.add(service);
    await service.initialize();
    await service.login(username, password);
    await service.changePassword(password, 'Changed phase four test password!');
    return service;
  }

  Future<Ticket> create(String owner, {String? team, String? assignee}) async {
    final type = owner == 'customer'
        ? TicketType.customerSupport
        : TicketType.internalIt;
    final category = (await tickets.options()).categories.firstWhere(
      (category) => category.type == type.code,
    );
    return tickets.create(
      title: 'Private $owner ticket',
      description: 'Private ticket body for $owner',
      type: type,
      categoryId: category.id,
      requesterId: ids[owner],
      teamId: team,
      assigneeId: assignee,
    );
  }

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ticketflow-phase4-');
    paths = AppPaths(temp.path);
    await Directory(paths.databaseDirectory).create(recursive: true);
    await Directory(paths.attachments).create(recursive: true);
    storage = AppDatabase(paths.databaseFile, factory: databaseFactoryFfi);
    auth = AuthService(
      storage,
      passwords: const PasswordService(rounds: 4),
      clock: () => now,
    );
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
    ids.clear();
    for (final user in await auth.listUsers()) {
      ids[user.username] = user.id;
    }
    tickets = TicketService(auth, clock: () => now);
    files = AttachmentService(tickets, paths.attachments);
    admin = AdministrationService(tickets, files);
    backups = BackupService(admin, files, paths);
    db = await storage.open();
  });
  tearDown(() async {
    for (final service in sessions) {
      service.dispose();
    }
    sessions.clear();
    auth.dispose();
    await storage.close();
    await temp.delete(recursive: true);
  });
  test(
    'reports and CSV share ticket scope, private activity, valid cycles and bounded filters',
    () async {
      await admin.team(name: 'Support', active: true, members: {ids['agent']!});
      final team = (await admin.load()).teams.single.id;
      final own = await create('employee', team: team);
      await create('other');
      await create('customer');
      await tickets.reply(
        own.id,
        own.version,
        'Internal confidential note',
        internal: true,
      );
      await admin.category(name: '=SUM(A1)', type: 'both', active: true);
      final formula = (await admin.load()).categories.firstWhere(
        (category) => category.name.startsWith('='),
      );
      await tickets.create(
        title: 'Formula test',
        description: 'Do not export raw descriptions',
        type: TicketType.internalIt,
        categoryId: formula.id,
        requesterId: ids['employee'],
      );
      await db.update(
        'sla_cycles',
        {'resolved_at': now.add(const Duration(hours: 2)).toIso8601String()},
        where: 'ticket_id=?',
        whereArgs: [own.id],
      );
      final customer = await session('customer'),
          employee = await session('employee'),
          agent = await session('agent');
      final employeeReports = ReportService(TicketService(employee));
      final employeeData = await employeeReports.load(range);
      expect(employeeData.total, 2);
      expect(employeeData.averageHours, closeTo(2, 0.00001));
      expect(employeeData.resolutionSamples, 1);
      final dash = await employeeReports.load(
        const ReportFilter(),
        dashboard: true,
      );
      expect(
        dash.recent.every(
          (event) => !event.$2.toLowerCase().contains('internal'),
        ),
        isTrue,
      );
      expect(
        (await ReportService(TicketService(customer)).load(range)).total,
        1,
      );
      expect((await ReportService(TicketService(agent)).load(range)).total, 1);
      expect((await ReportService(tickets).load(range)).total, 4);
      final csv = utf8.decode(await employeeReports.csv(range));
      expect(csv, contains("'=SUM(A1)"));
      expect(csv, isNot(contains('Private other ticket')));
      expect(csv, isNot(contains('Internal confidential note')));
      expect(csv, isNot(contains('Do not export raw descriptions')));
      await expectLater(
        employeeReports.load(
          ReportFilter.days(now.subtract(const Duration(days: 400)), now),
        ),
        throwsA(isA<AccountFailure>()),
      );
      await expectLater(
        employeeReports.load(
          ReportFilter(
            from: range.from,
            until: range.until,
            assigneeId: ids['agent'],
          ),
        ),
        throwsA(isA<AccountFailure>()),
      );
      await db.rawDelete(
        'DELETE FROM role_permissions WHERE role_id=(SELECT role_id FROM users WHERE id=?) AND permission_id=(SELECT id FROM permissions WHERE code=?)',
        [ids['employee'], Permissions.viewOwn],
      );
      await expectLater(
        employeeReports.csv(range),
        throwsA(isA<AccountFailure>()),
      );
    },
  );
  test(
    'administration enforces permissions, assignments, category compatibility and audit rollback',
    () async {
      final ordinary = await session('employee'),
          ordinaryTickets = TicketService(ordinary);
      final denied = AdministrationService(
        ordinaryTickets,
        AttachmentService(ordinaryTickets, paths.attachments),
      );
      await expectLater(denied.load(), throwsA(isA<AccountFailure>()));
      await expectLater(
        denied.category(name: 'Denied', type: 'both', active: true),
        throwsA(isA<AccountFailure>()),
      );
      await expectLater(
        admin.team(name: 'Invalid', active: true, members: {ids['employee']!}),
        throwsA(isA<AccountFailure>()),
      );
      await admin.team(name: 'Support', active: true, members: {ids['agent']!});
      final team = (await admin.load()).teams.single;
      final ticket = await create(
        'employee',
        team: team.id,
        assignee: ids['agent'],
      );
      await expectLater(
        admin.category(
          id: ticket.categoryId,
          name: 'Changed',
          type: 'customer_support',
          active: true,
        ),
        throwsA(isA<AccountFailure>()),
      );
      await expectLater(
        admin.team(id: team.id, name: team.name, active: true, members: {}),
        throwsA(isA<AccountFailure>()),
      );
      await expectLater(
        admin.team(
          id: team.id,
          name: team.name,
          active: false,
          members: team.members,
        ),
        throwsA(isA<AccountFailure>()),
      );
      final agent = await session('agent');
      await agent.refreshCurrentUser();
      final before = agent.generation;
      await tickets.assign(ticket.id, ticket.version, assigneeId: ids['agent']);
      await admin.team(id: team.id, name: team.name, active: true, members: {});
      await agent.refreshCurrentUser();
      expect(agent.generation, greaterThan(before));
      await db.execute(
        "CREATE TRIGGER reject_category_audit BEFORE INSERT ON security_audit WHEN NEW.action='category_created' BEGIN SELECT RAISE(ABORT,'test rollback'); END",
      );
      await expectLater(
        admin.category(name: 'Must roll back', type: 'both', active: true),
        throwsA(isA<AccountFailure>()),
      );
      expect(
        await db.query(
          'categories',
          where: 'name=?',
          whereArgs: ['Must roll back'],
        ),
        isEmpty,
      );
      await db.execute('DROP TRIGGER reject_category_audit');
      await expectLater(
        admin.category(name: ' hardware ', type: 'internal_it', active: true),
        throwsA(isA<AccountFailure>()),
      );
      await db.rawDelete(
        'DELETE FROM role_permissions WHERE role_id=(SELECT role_id FROM users WHERE id=?) AND permission_id=(SELECT id FROM permissions WHERE code=?)',
        [ids['owner'], Permissions.manageSettings],
      );
      await expectLater(backups.create(), throwsA(isA<AccountFailure>()));
    },
  );
  test(
    'coherent backup rejects corruption and unconfirmed restore; atomic activation preserves previous workspace',
    () async {
      final ticket = await create('employee');
      await files.add(ticket.id, ticket.version, [
        AttachmentInput(
          'private.txt',
          () => Stream.value(utf8.encode('Private attachment bytes')),
        ),
      ], internal: true);
      final package = await backups.create();
      await backups.validatePackage(package);
      final manifest =
          jsonDecode(
                await File(p.join(package, 'manifest.json')).readAsString(),
              )
              as Map<String, dynamic>;
      final key = (manifest['files'] as List).single['key'] as String;
      final saved = File(p.join(package, 'attachments', key)),
          original = await saved.readAsBytes();
      await expectLater(
        backups.restore(package, confirmed: false),
        throwsA(isA<AccountFailure>()),
      );
      expect(await WorkspaceLocation.resolve(paths.root), paths.root);
      await saved.writeAsString('corrupt', flush: true);
      await expectLater(
        backups.restore(package, confirmed: true),
        throwsA(isA<AccountFailure>()),
      );
      expect(await WorkspaceLocation.resolve(paths.root), paths.root);
      await saved.writeAsBytes(original, flush: true);
      await create('other');
      await backups.restore(package, confirmed: true);
      final selected = await WorkspaceLocation.resolve(paths.root);
      expect(selected, isNot(paths.root));
      final restored = await storage.openDetached(
        p.join(selected, 'database', 'ticketflow.db'),
      );
      expect((await restored.query('tickets')).length, 1);
      expect(
        (await restored.query(
          'security_audit',
          where: 'action=?',
          whereArgs: ['workspace_restored'],
        )).length,
        1,
      );
      await restored.close();
      expect(
        await File(p.join(selected, 'attachments', key)).readAsBytes(),
        original,
      );
      final previous = await storage.openDetached(paths.databaseFile);
      expect((await previous.query('tickets')).length, 2);
      await previous.close();
      expect(
        (await Directory(
          p.join(paths.root, 'backups', 'manual'),
        ).list().toList()).whereType<Directory>().length,
        2,
      );
      await expectLater(
        ReportService(tickets).load(range),
        throwsA(isA<AccountFailure>()),
      );
      // An unselected interrupted staging generation does not change startup selection.
      await Directory(
        p.join(paths.root, 'workspaces', const Uuid().v4(), 'database'),
      ).create(recursive: true);
      expect(await WorkspaceLocation.resolve(paths.root), selected);
    },
  );
  test(
    'maintenance is conservative, repeatable, quota aware and excludes active attachment operations',
    () async {
      final ticket = await create('employee');
      await files.add(ticket.id, ticket.version, [
        AttachmentInput('keep.txt', () => Stream.value(utf8.encode('Keep me'))),
      ]);
      final row = (await db.query('attachments')).single,
          key = row['storage_key'] as String;
      final old = now.subtract(const Duration(hours: 48));
      await File(p.join(paths.attachments, key)).setLastModified(old);
      final orphan = File(
        p.join(paths.attachments, '${const Uuid().v4()}.txt'),
      );
      await orphan.writeAsString('orphan');
      await orphan.setLastModified(old);
      final fresh = File(p.join(paths.attachments, '${const Uuid().v4()}.txt'));
      await fresh.writeAsString('fresh');
      await fresh.setLastModified(now);
      await Directory(
        p.join(paths.attachments, '.staging'),
      ).create(recursive: true);
      final part = File(
        p.join(paths.attachments, '.staging', '${const Uuid().v4()}.part'),
      );
      await part.writeAsString('abandoned');
      await part.setLastModified(old);
      final missingId = const Uuid().v4();
      await db.insert('attachments', {
        ...row,
        'id': missingId,
        'storage_key': '$missingId.txt',
      });
      final stagedId = const Uuid().v4();
      await db.insert('attachments', {
        ...row,
        'id': stagedId,
        'storage_key': '$stagedId.txt',
        'state': 'staged',
        'updated_at': old.toIso8601String(),
      });
      final cleanup = AttachmentMaintenanceService(
        admin,
        files,
        clock: () => now,
      );
      final released = Completer<void>();
      final active = files.coordinator.attachment(() => released.future);
      await expectLater(cleanup.run(), throwsA(isA<AccountFailure>()));
      await expectLater(backups.create(), throwsA(isA<AccountFailure>()));
      released.complete();
      await active;
      final result = await cleanup.run();
      expect(result.failed, 1);
      expect(result.readyMissing, 1);
      expect(result.deleted, 2);
      expect(await File(p.join(paths.attachments, key)).exists(), isTrue);
      expect(await fresh.exists(), isTrue);
      expect(await orphan.exists(), isFalse);
      final repeated = await cleanup.run();
      expect(repeated.deleted, 0);
      expect(repeated.readyMissing, 0);
      expect(repeated.failed, 0);
      await admin.policy(
        const StoragePolicy(quotaBytes: 10 * 1024 * 1024, cleanupHours: 48),
      );
      expect((await admin.load()).policy.cleanupHours, 48);
      await expectLater(
        admin.policy(const StoragePolicy(cleanupHours: 1)),
        throwsA(isA<AccountFailure>()),
      );
      await db.update(
        'attachments',
        {'byte_size': 10 * 1024 * 1024},
        where: 'id=?',
        whereArgs: [row['id']],
      );
      final current = await tickets.detail(ticket.id);
      await expectLater(
        files.add(ticket.id, current.ticket.version, [
          AttachmentInput(
            'over.txt',
            () => Stream.value(utf8.encode('Over quota')),
          ),
        ]),
        throwsA(isA<AccountFailure>()),
      );
      expect(await File(p.join(paths.attachments, key)).exists(), isTrue);
    },
  );
}
