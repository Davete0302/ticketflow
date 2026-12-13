import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../constants/database_constants.dart';
import '../logging/app_logger.dart';
import '../models/user.dart';
import '../storage/workspace_location.dart';
import 'administration_service.dart';
import 'attachment_service.dart';
import 'password_service.dart';
import 'path_service.dart';
import 'storage_policy.dart';

class BackupService {
  BackupService(this.admin, this.files, this.paths);
  final AdministrationService admin;
  final AttachmentService files;
  final AppPaths paths;
  static const maxDatabase = 256 * 1024 * 1024,
      maxTotal = 1024 * 1024 * 1024,
      maxFiles = 10000;
  Future<String> _digest(File file) async =>
      (await sha256.bind(file.openRead()).first).toString();
  Future<void> _copy(File source, String destination) async {
    final file = await source.copy(destination),
        handle = await File(destination).open(mode: FileMode.append);
    try {
      await handle.flush();
    } finally {
      await handle.close();
    }
    if (!await file.exists()) throw const AccountFailure('Backup copy failed.');
  }

  Future<File> _safeFile(String folder, String relative) async {
    if (relative.contains('..') || p.isAbsolute(relative))
      throw const AccountFailure('Invalid backup path.');
    final canonical = await Directory(folder).resolveSymbolicLinks(),
        file = File(p.join(canonical, relative));
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
            FileSystemEntityType.file ||
        !p.isWithin(canonical, await file.resolveSymbolicLinks()))
      throw const AccountFailure(
        'Backup files must be regular files inside the package.',
      );
    return file;
  }

  Future<Map<String, dynamic>> _validate(
    String folder, {
    String database = 'database.db',
  }) async {
    final manifest = await _safeFile(folder, 'manifest.json');
    if (await manifest.length() > 2 * 1024 * 1024)
      throw const AccountFailure('Backup manifest is too large.');
    final json =
        jsonDecode(await manifest.readAsString()) as Map<String, dynamic>;
    if (json['format'] != 1 ||
        json['application'] != 'ticketing_system' ||
        json['schema'] != DatabaseConstants.schemaVersion ||
        json['files'] is! List)
      throw const AccountFailure(
        'This backup format/schema is not compatible.',
      );
    final entries = (json['files'] as List).cast<Map<String, dynamic>>();
    if (entries.length > maxFiles)
      throw const AccountFailure('Backup file limit exceeded.');
    final dbFile = await _safeFile(folder, database);
    if (await dbFile.length() > maxDatabase ||
        await _digest(dbFile) != json['database_sha256'])
      throw const AccountFailure('Backup database integrity check failed.');
    final db = await admin.tickets.auth.database.openDetached(dbFile.path);
    List<Map<String, Object?>> ready;
    try {
      if (await db.getVersion() != DatabaseConstants.schemaVersion ||
          (await db.rawQuery('PRAGMA integrity_check')).single.values.single !=
              'ok' ||
          (await db.rawQuery('PRAGMA foreign_key_check')).isNotEmpty)
        throw const AccountFailure('Backup database validation failed.');
      // A version number alone does not prove that a database is usable.
      const required = {
        'app_metadata': 'key,value,created_at',
        'users':
            'id,username,email,name,password_hash,role_id,active,must_change_password,last_login_at,created_at,updated_at',
        'roles': 'id,code,name,created_at,updated_at',
        'permissions': 'id,code,description,created_at,updated_at',
        'role_permissions': 'role_id,permission_id',
        'security_audit':
            'id,action,actor_id,target_user_id,occurred_at,metadata_json',
        'teams': 'id,name,active,created_at,updated_at',
        'team_members': 'team_id,user_id',
        'categories':
            'id,name,ticket_type,default_team_id,active,created_at,updated_at',
        'ticket_sequences': 'scope,next_value',
        'tickets':
            'id,reference,title,description,type,category_id,priority,requester_id,creator_id,assignee_id,team_id,status,version,resolved_at,closed_at,cancelled_at,reopened_at,created_at,updated_at',
        'comments':
            'id,ticket_id,author_id,body,visibility,created_at,updated_at',
        'attachments':
            'id,ticket_id,comment_id,uploader_id,original_name,storage_key,mime_type,byte_size,sha256,visibility,state,created_at,updated_at',
        'ticket_activity':
            'id,ticket_id,actor_id,actor_kind,action,occurred_at,old_values_json,new_values_json,description,visibility,request_id',
        'ticket_sla':
            'ticket_id,created_at,first_response_at,cycle,cycle_started_at,resolved_at,pending_started_at,pending_resume_status,pending_reason',
        'sla_cycles':
            'id,ticket_id,cycle,started_at,first_response_at,resolved_at,ended_at,end_status',
        'sla_pauses': 'id,ticket_id,cycle,started_at,ended_at,reason',
      };
      for (final table in required.entries) {
        final columns = (await db.rawQuery(
          'PRAGMA table_info(${table.key})',
        )).map((row) => row['name']).toSet();
        if (!columns.containsAll(table.value.split(',')))
          throw const AccountFailure('Backup schema is incomplete.');
      }
      await StoragePolicy.load(db);
      final admins =
          (await db.rawQuery(
                "SELECT COUNT(*) n FROM users u JOIN roles r ON r.id=u.role_id WHERE u.active=1 AND r.code='administrator'",
              )).single['n']
              as int;
      if (admins < 1)
        throw const AccountFailure(
          'A restore requires a valid active administrator in the backup.',
        );
      ready = await db.query(
        'attachments',
        columns: ['storage_key', 'byte_size', 'sha256'],
        where: 'state=?',
        whereArgs: ['ready'],
        limit: maxFiles + 1,
      );
    } finally {
      await db.close();
    }
    if (ready.length != entries.length || ready.length > maxFiles)
      throw const AccountFailure(
        'Backup attachment manifest does not match the database.',
      );
    final indexed = {for (final row in ready) row['storage_key']: row};
    final keys = <String>{};
    var total = await dbFile.length();
    for (final entry in entries) {
      final key = entry['key'];
      if (key is! String ||
          !RegExp(r'^[0-9a-f-]{36}\.(pdf|txt|png|jpg|jpeg)$').hasMatch(key) ||
          !keys.add(key))
        throw const AccountFailure('Invalid backup attachment key.');
      final row = indexed[key];
      if (row == null)
        throw const AccountFailure('Unexpected backup attachment.');
      final file = await _safeFile(folder, p.join('attachments', key)),
          size = await file.length();
      total += size;
      if (size < 1 ||
          size > 10 * 1024 * 1024 ||
          total > maxTotal ||
          size != row['byte_size'] ||
          size != entry['bytes'] ||
          entry['sha256'] != row['sha256'] ||
          await _digest(file) != row['sha256'])
        throw const AccountFailure('Backup attachment integrity check failed.');
    }
    return json;
  }

  Future<String> _capture(Database db, User actor, String parent) async {
    final directory = Directory(parent);
    await directory.create(recursive: true);
    final id = const Uuid().v4(),
        pending = p.join(parent, '.pending-$id'),
        target = p.join(parent, 'TicketFlow-$id.ticketflow');
    await Directory(p.join(pending, 'attachments')).create(recursive: true);
    await admin.audit(db, actor, 'backup_requested', {'package_id': id});
    final snapshot = p.join(pending, 'database.db');
    await db.execute('VACUUM INTO ?', [snapshot]);
    final handle = await File(snapshot).open(mode: FileMode.append);
    try {
      await handle.flush();
    } finally {
      await handle.close();
    }
    final copy = await admin.tickets.auth.database.openDetached(snapshot);
    List<Map<String, Object?>> ready;
    try {
      ready = await copy.query(
        'attachments',
        columns: ['storage_key', 'byte_size', 'sha256'],
        where: 'state=?',
        whereArgs: ['ready'],
        limit: maxFiles + 1,
      );
    } finally {
      await copy.close();
    }
    if (ready.length > maxFiles)
      throw const AccountFailure('Backup file limit exceeded.');
    final entries = <Map<String, Object?>>[];
    var total = await File(snapshot).length();
    for (final row in ready) {
      final key = row['storage_key'] as String;
      if (!RegExp(r'^[0-9a-f-]{36}\.(pdf|txt|png|jpg|jpeg)$').hasMatch(key))
        throw const AccountFailure('Invalid attachment metadata.');
      final source = await _safeFile(paths.attachments, key);
      total += await source.length();
      if (total > maxTotal)
        throw const AccountFailure('Backup package exceeds 1 GiB.');
      await _copy(source, p.join(pending, 'attachments', key));
      entries.add({
        'key': key,
        'bytes': row['byte_size'],
        'sha256': row['sha256'],
      });
    }
    final manifest = {
      'format': 1,
      'application': 'ticketing_system',
      'schema': DatabaseConstants.schemaVersion,
      'created_at': admin.tickets.now,
      'database_sha256': await _digest(File(snapshot)),
      'files': entries,
    };
    await File(
      p.join(pending, 'manifest.json'),
    ).writeAsString(jsonEncode(manifest), flush: true);
    await _validate(pending);
    await Directory(pending).rename(target);
    await admin.audit(db, actor, 'backup_created', {'package_id': id});
    AppLogger.log(
      LogCategory.success,
      'Coherent database and attachment backup created',
    );
    return target;
  }

  Future<void> validatePackage(String source) => files.coordinator.maintenance(
    () => admin.tickets.auth.administratorMaintenance((db, actor) async {
      await _validate(source);
    }),
  );
  Future<String> create({String? parent}) => files.coordinator.maintenance(
    () => admin.tickets.auth.administratorMaintenance((db, actor) async {
      final destination = parent ?? p.join(paths.root, 'backups', 'manual');
      final absolute = p.normalize(p.absolute(destination));
      if ((p.equals(p.normalize(paths.root), absolute) ||
              p.isWithin(p.normalize(paths.root), absolute)) &&
          !p.isWithin(p.join(paths.root, 'backups'), absolute))
        throw const AccountFailure(
          'Choose an export location outside active application storage.',
        );
      return _capture(db, actor, absolute);
    }),
  );
  Future<void> restore(
    String source, {
    required bool confirmed,
  }) => files.coordinator.maintenance(
    () => admin.tickets.auth.administratorMaintenance((db, actor) async {
      if (!confirmed)
        throw const AccountFailure(
          'Explicit administrator confirmation is required.',
        );
      final manifest = await _validate(source);
      await admin.audit(db, actor, 'restore_requested', {
        'source_schema': manifest['schema'],
      });
      await _capture(db, actor, p.join(paths.root, 'backups', 'manual'));
      final id = const Uuid().v4(),
          generation = p.join(paths.root, 'workspaces', id);
      await Directory(p.join(generation, 'database')).create(recursive: true);
      await Directory(
        p.join(generation, 'attachments'),
      ).create(recursive: true);
      final sourceDb = await _safeFile(source, 'database.db');
      final stageDb = p.join(generation, 'database', 'ticketflow.db');
      await _copy(sourceDb, stageDb);
      for (final entry
          in (manifest['files'] as List).cast<Map<String, dynamic>>()) {
        final file = await _safeFile(
          source,
          p.join('attachments', entry['key'] as String),
        );
        await _copy(
          file,
          p.join(generation, 'attachments', entry['key'] as String),
        );
      }
      // Verify the copied package again; a source may change after its first check.
      await File(
        p.join(generation, 'manifest.json'),
      ).writeAsString(jsonEncode(manifest), flush: true);
      await _validate(
        generation,
        database: p.join('database', 'ticketflow.db'),
      );
      final restored = await admin.tickets.auth.database.openDetached(
        stageDb,
        readOnly: false,
      );
      try {
        await restored.execute('PRAGMA foreign_keys=ON');
        final target = (await restored.rawQuery(
          "SELECT u.id FROM users u JOIN roles r ON r.id=u.role_id WHERE u.active=1 AND r.code='administrator' ORDER BY u.id LIMIT 1",
        )).single['id'];
        await restored.insert('security_audit', {
          'id': const Uuid().v4(),
          'action': 'workspace_restored',
          'actor_id': null,
          'target_user_id': target,
          'occurred_at': admin.tickets.now,
          'metadata_json': jsonEncode({
            'confirmed_by_previous_actor': actor.id,
            'generation': id,
          }),
        });
      } finally {
        await restored.close();
      }
      manifest['database_sha256'] = await _digest(File(stageDb));
      await File(
        p.join(generation, 'manifest.json'),
      ).writeAsString(jsonEncode(manifest), flush: true);
      await _validate(
        generation,
        database: p.join('database', 'ticketflow.db'),
      );
      await File(
        p.join(generation, 'ready.json'),
      ).writeAsString(jsonEncode({'format': 1, 'generation': id}), flush: true);
      await admin.tickets.auth.database.close();
      await WorkspaceLocation.activate(paths.root, id);
      admin.tickets.auth.dispose();
      files.coordinator.retire();
      AppLogger.log(
        LogCategory.success,
        'Validated workspace activated; sign-in required',
      );
    }),
  );
}
