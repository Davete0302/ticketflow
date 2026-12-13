import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../constants/auth_constants.dart';
import '../models/ticket.dart';
import '../models/user.dart';
import 'attachment_service.dart';
import 'password_service.dart';
import 'storage_policy.dart';
import 'ticket_service.dart';

class ManagedTeam {
  const ManagedTeam(this.id, this.name, this.active, this.members);
  final String id, name;
  final bool active;
  final Set<String> members;
}

class AdministrationData {
  const AdministrationData(
    this.categories,
    this.teams,
    this.staff,
    this.policy,
  );
  final List<TicketCategory> categories;
  final List<ManagedTeam> teams;
  final List<TicketPerson> staff;
  final StoragePolicy policy;
}

class AdministrationService {
  AdministrationService(this.tickets, this.files);
  final TicketService tickets;
  final AttachmentService files;
  void _allowed(User actor, Set<String> grants) {
    if (actor.role != UserRole.administrator ||
        !grants.contains(Permissions.manageSettings))
      throw const AccountFailure(
        'Administrator settings permission is required.',
      );
  }

  Future<void> audit(
    DatabaseExecutor db,
    User actor,
    String action,
    Map<String, Object?> metadata, {
    String? target,
  }) async {
    await db.insert('security_audit', {
      'id': const Uuid().v4(),
      'action': action,
      'actor_id': actor.id,
      'target_user_id': target ?? actor.id,
      'occurred_at': tickets.now,
      'metadata_json': jsonEncode(metadata),
    });
  }

  String _name(String value) {
    final text = value.trim();
    if (text.isEmpty || text.length > 80)
      throw const AccountFailure('Use a name containing 1–80 characters.');
    return text;
  }

  Future<AdministrationData> load() => tickets.auth.authorizedTransaction((
    db,
    actor,
    grants,
  ) async {
    _allowed(actor, grants);
    final members = await db.query('team_members'),
        rows = await db.query('teams', orderBy: 'name', limit: 201),
        categories = await db.query('categories', orderBy: 'name', limit: 501);
    if (rows.length > 200 || categories.length > 500)
      throw const AccountFailure(
        'Administration list limit exceeded. Maintenance is required.',
      );
    final staff = await db.rawQuery(
      "SELECT u.id,u.name,r.code FROM users u JOIN roles r ON r.id=u.role_id WHERE u.active=1 AND r.code IN('administrator','support_agent') ORDER BY u.name,u.id LIMIT 1001",
    );
    if (staff.length > 1000)
      throw const AccountFailure('Staff list limit exceeded.');
    return AdministrationData(
      categories.map(TicketCategory.fromRow).toList(),
      rows
          .map(
            (row) => ManagedTeam(
              row['id'] as String,
              row['name'] as String,
              row['active'] == 1,
              members
                  .where((member) => member['team_id'] == row['id'])
                  .map((member) => member['user_id'] as String)
                  .toSet(),
            ),
          )
          .toList(),
      staff
          .map(
            (row) => TicketPerson(
              row['id'] as String,
              row['name'] as String,
              row['code'] as String,
            ),
          )
          .toList(),
      await StoragePolicy.load(db),
    );
  });
  Future<void> category({
    String? id,
    required String name,
    required String type,
    required bool active,
    String? defaultTeam,
  }) async {
    await tickets.auth.authorizedTransaction((db, actor, grants) async {
      _allowed(actor, grants);
      final text = _name(name);
      if (!{'internal_it', 'customer_support', 'both'}.contains(type))
        throw const AccountFailure('Choose a valid ticket type.');
      if ((await db.rawQuery(
        'SELECT 1 FROM categories WHERE lower(trim(name))=lower(?) AND ticket_type=? AND id!=? LIMIT 1',
        [text, type, id ?? ''],
      )).isNotEmpty)
        throw const AccountFailure(
          'That category/type combination already exists.',
        );
      final old = id == null
          ? null
          : (await db.query(
              'categories',
              where: 'id=?',
              whereArgs: [id],
            )).single;
      if (id != null &&
          type != 'both' &&
          (await db.rawQuery(
            'SELECT 1 FROM tickets WHERE category_id=? AND type!=? LIMIT 1',
            [id, type],
          )).isNotEmpty)
        throw const AccountFailure(
          'Existing tickets require this category to keep its current type or support both types.',
        );
      if (defaultTeam != null &&
          (old?['default_team_id'] != defaultTeam || active) &&
          (await db.query(
            'teams',
            where: 'id=? AND active=1',
            whereArgs: [defaultTeam],
          )).isEmpty)
        throw const AccountFailure('Choose an active default team.');
      final values = <String, Object?>{
        'name': text,
        'ticket_type': type,
        'active': active ? 1 : 0,
        'default_team_id': defaultTeam,
        'updated_at': tickets.now,
      };
      final key = id ?? const Uuid().v4();
      if (id == null) {
        await db.insert('categories', {
          'id': key,
          ...values,
          'created_at': tickets.now,
        });
      } else {
        await db.update('categories', values, where: 'id=?', whereArgs: [id]);
      }
      await audit(
        db,
        actor,
        id == null ? 'category_created' : 'category_updated',
        {'category_id': key, 'old': old, 'new': values},
      );
    });
    tickets.changed();
  }

  Future<void> team({
    String? id,
    required String name,
    required bool active,
    required Set<String> members,
  }) async {
    await tickets.auth.authorizedTransaction((db, actor, grants) async {
      _allowed(actor, grants);
      tickets.permission(grants, Permissions.manageUsers);
      final text = _name(name);
      if ((await db.rawQuery(
        'SELECT 1 FROM teams WHERE lower(trim(name))=lower(?) AND id!=? LIMIT 1',
        [text, id ?? ''],
      )).isNotEmpty)
        throw const AccountFailure('That team name already exists.');
      final old = id == null
          ? null
          : (await db.query('teams', where: 'id=?', whereArgs: [id])).single;
      final previous = id == null
          ? <String>{}
          : (await db.query(
              'team_members',
              where: 'team_id=?',
              whereArgs: [id],
            )).map((row) => row['user_id'] as String).toSet();
      if (!active &&
          id != null &&
          (await db.rawQuery(
            "SELECT 1 FROM tickets WHERE team_id=? AND status IN('open','in_progress','pending') LIMIT 1",
            [id],
          )).isNotEmpty)
        throw const AccountFailure(
          'Re-route active tickets before deactivating this team.',
        );
      for (final user in members.difference(previous)) {
        if ((await db.rawQuery(
          "SELECT 1 FROM users u JOIN roles r ON r.id=u.role_id WHERE u.id=? AND u.active=1 AND r.code IN('administrator','support_agent')",
          [user],
        )).isEmpty)
          throw const AccountFailure(
            'Only active support staff can join teams.',
          );
      }
      for (final removed in previous.difference(members)) {
        if ((await db.rawQuery(
          "SELECT 1 FROM tickets WHERE team_id=? AND assignee_id=? AND status IN('open','in_progress','pending') LIMIT 1",
          [id, removed],
        )).isNotEmpty)
          throw const AccountFailure(
            'Reassign active tickets before removing their assignee from the team.',
          );
      }
      if (active &&
          members.isEmpty &&
          id != null &&
          (await db.rawQuery(
            "SELECT 1 FROM tickets WHERE team_id=? AND assignee_id IS NULL AND status IN('open','in_progress','pending') LIMIT 1",
            [id],
          )).isNotEmpty)
        throw const AccountFailure(
          'Keep an eligible member or re-route unassigned active tickets first.',
        );
      final key = id ?? const Uuid().v4(),
          values = <String, Object?>{
            'name': text,
            'active': active ? 1 : 0,
            'updated_at': tickets.now,
          };
      if (id == null) {
        await db.insert('teams', {
          'id': key,
          ...values,
          'created_at': tickets.now,
        });
      } else {
        await db.update('teams', values, where: 'id=?', whereArgs: [id]);
      }
      for (final user in previous.difference(members)) {
        await db.delete(
          'team_members',
          where: 'team_id=? AND user_id=?',
          whereArgs: [key, user],
        );
        await audit(db, actor, 'team_member_removed', {
          'team_id': key,
        }, target: user);
      }
      for (final user in members.difference(previous)) {
        await db.insert('team_members', {'team_id': key, 'user_id': user});
        await audit(db, actor, 'team_member_added', {
          'team_id': key,
        }, target: user);
      }
      if (!active)
        await db.update(
          'categories',
          {'default_team_id': null, 'updated_at': tickets.now},
          where: 'default_team_id=?',
          whereArgs: [key],
        );
      await audit(db, actor, id == null ? 'team_created' : 'team_updated', {
        'team_id': key,
        'old': old,
        'new': values,
      });
    });
    tickets.changed();
  }

  Future<void> policy(StoragePolicy policy) async {
    policy.validate();
    await tickets.auth.authorizedTransaction((db, actor, grants) async {
      _allowed(actor, grants);
      final used =
          (await db.rawQuery(
                "SELECT COALESCE(SUM(byte_size),0) n FROM attachments WHERE state IN('ready','staged')",
              )).single['n']
              as int;
      if (policy.quotaBytes < used ||
          policy.quotaBytes < await files.physicalBytes())
        throw const AccountFailure(
          'Quota cannot be less than current storage usage.',
        );
      final old = await StoragePolicy.load(db);
      await db.rawInsert(
        'INSERT INTO app_metadata(key,value,created_at) VALUES(?,?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value',
        ['attachment_policy', jsonEncode(policy.toJson()), tickets.now],
      );
      await audit(db, actor, 'attachment_policy_updated', {
        'old': old.toJson(),
        'new': policy.toJson(),
      });
    });
  }
}
