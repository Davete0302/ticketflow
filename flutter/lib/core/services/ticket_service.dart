import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../constants/app_constants.dart';
import '../constants/auth_constants.dart';
import '../constants/ticket_constants.dart';
import '../logging/app_logger.dart';
import '../models/ticket.dart';
import '../models/user.dart';
import 'auth_service.dart';
import 'password_service.dart';

class TicketFailure extends AccountFailure {
  const TicketFailure(super.message, {this.conflict = false});
  final bool conflict;
}

class TicketService {
  TicketService(this.auth, {DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());
  final ValueNotifier<int> revision = ValueNotifier(0);
  void changed() => revision.value++;
  Future<T> _write<T>(
    Future<T> Function(Transaction, User, Set<String>) work,
  ) async {
    final result = await auth.authorizedTransaction(work);
    changed();
    return result;
  }

  final AuthService auth;
  final DateTime Function() _clock;
  String get now => _clock().toUtc().toIso8601String();
  static const select =
      '''SELECT t.*,c.name category_name,r.name requester_name,cr.name creator_name,a.name assignee_name,tm.name team_name
    FROM tickets t JOIN categories c ON c.id=t.category_id JOIN users r ON r.id=t.requester_id JOIN users cr ON cr.id=t.creator_id
    LEFT JOIN users a ON a.id=t.assignee_id LEFT JOIN teams tm ON tm.id=t.team_id''';
  bool staff(User actor) =>
      actor.role == UserRole.administrator ||
      actor.role == UserRole.supportAgent;
  void permission(Set<String> grants, String code) {
    if (!grants.contains(code)) {
      AppLogger.log(LogCategory.warning, 'Ticket action not authorized');
      throw const TicketFailure('This action is not permitted.');
    }
  }

  (String, List<Object?>) scope(
    User actor,
    Set<String> grants, {
    bool staffOnly = false,
  }) {
    if (actor.role == UserRole.administrator &&
        grants.contains(Permissions.viewAllTickets)) {
      return ('1=1', []);
    }
    final parts = <String>[], args = <Object?>[];
    if (actor.role == UserRole.supportAgent &&
        grants.contains(Permissions.viewSupportTickets)) {
      parts.add(
        '(t.assignee_id=? OR t.team_id IN(SELECT m.team_id FROM team_members m JOIN teams x ON x.id=m.team_id WHERE m.user_id=? AND x.active=1))',
      );
      args.addAll([actor.id, actor.id]);
    }
    if (!staffOnly && grants.contains(Permissions.viewOwn)) {
      parts.add(
        '(t.requester_id=?${actor.role == UserRole.employee
            ? " AND t.type='internal_it'"
            : actor.role == UserRole.customer
            ? " AND t.type='customer_support'"
            : ''})',
      );
      args.add(actor.id);
    }
    return (parts.isEmpty ? '0=1' : '(${parts.join(' OR ')})', args);
  }

  Future<Ticket> visible(
    Transaction db,
    User actor,
    Set<String> grants,
    String id, {
    int? version,
  }) async {
    final visibility = scope(actor, grants);
    final rows = await db.rawQuery(
      '$select WHERE t.id=? AND ${visibility.$1}',
      [id, ...visibility.$2],
    );
    if (rows.isEmpty) {
      AppLogger.log(LogCategory.warning, 'Ticket access rejected');
      throw const TicketFailure(TicketLabels.unavailable);
    }
    final ticket = Ticket.fromRow(rows.single);
    if (version != null && ticket.version != version) {
      AppLogger.log(LogCategory.warning, 'Stale ticket update rejected');
      throw const TicketFailure(TicketLabels.conflict, conflict: true);
    }
    return ticket;
  }

  Future<bool> staffAccess(
    Transaction db,
    User actor,
    Set<String> grants,
    Ticket ticket,
  ) async {
    if (actor.role == UserRole.administrator &&
        grants.contains(Permissions.viewAllTickets)) {
      return true;
    }
    if (actor.role != UserRole.supportAgent ||
        !grants.contains(Permissions.viewSupportTickets)) {
      return false;
    }
    if (ticket.assigneeId == actor.id) return true;
    return (await db.rawQuery(
      'SELECT 1 FROM team_members m JOIN teams t ON t.id=m.team_id WHERE m.team_id=? AND m.user_id=? AND t.active=1',
      [ticket.teamId, actor.id],
    )).isNotEmpty;
  }

  Future<void> _staffAction(
    Transaction db,
    User actor,
    Set<String> grants,
    Ticket ticket,
    String code,
  ) async {
    if (!await staffAccess(db, actor, grants, ticket)) {
      throw const TicketFailure('This action is not permitted.');
    }
    permission(grants, code);
  }

  void active(Ticket ticket) {
    if (TicketRules.terminal(ticket.status)) {
      throw const TicketFailure(
        'Reopen this ticket before making changes or adding replies/files.',
      );
    }
  }

  String _text(String value, int limit, String field) {
    final result = value.trim();
    if (result.isEmpty || result.runes.length > limit) {
      throw TicketFailure(
        '$field is required and must contain at most $limit characters.',
      );
    }
    return result;
  }

  Future<void> activity(
    Transaction db,
    Ticket ticket,
    User actor,
    String action,
    String description, {
    String visibility = 'public',
    Map<String, Object?>? old,
    Map<String, Object?>? values,
    String? requestId,
  }) async {
    await db.insert('ticket_activity', {
      'id': const Uuid().v4(),
      'ticket_id': ticket.id,
      'actor_id': actor.id,
      'actor_kind': 'user',
      'action': action,
      'occurred_at': now,
      'old_values_json': old == null ? null : jsonEncode(old),
      'new_values_json': values == null ? null : jsonEncode(values),
      'description': description,
      'visibility': visibility,
      'request_id': requestId,
    });
  }

  Future<void> bump(
    Transaction db,
    Ticket ticket,
    Map<String, Object?> values,
  ) async {
    final count = await db.update(
      'tickets',
      {...values, 'version': ticket.version + 1, 'updated_at': now},
      where: 'id=? AND version=?',
      whereArgs: [ticket.id, ticket.version],
    );
    if (count != 1) {
      throw const TicketFailure(TicketLabels.conflict, conflict: true);
    }
  }

  Future<TicketCategory> _category(
    Transaction db,
    String id,
    TicketType type, {
    bool requireActive = true,
  }) async {
    final rows = await db.query('categories', where: 'id=?', whereArgs: [id]);
    if (rows.isEmpty) {
      throw const TicketFailure('Choose an available category.');
    }
    final category = TicketCategory.fromRow(rows.single);
    if (!category.supports(type) || (requireActive && !category.active)) {
      throw const TicketFailure(
        'Choose an active category compatible with this ticket type.',
      );
    }
    return category;
  }

  Future<void> _assignment(
    Transaction db,
    String? assignee,
    String? team,
  ) async {
    if (team != null &&
        (await db.query(
          'teams',
          where: 'id=? AND active=1',
          whereArgs: [team],
        )).isEmpty) {
      throw const TicketFailure('Choose an active team.');
    }
    if (assignee == null) return;
    final users = await db.rawQuery(
      "SELECT r.code FROM users u JOIN roles r ON r.id=u.role_id WHERE u.id=? AND u.active=1 AND r.code IN('administrator','support_agent')",
      [assignee],
    );
    if (users.isEmpty) {
      throw const TicketFailure('Assignee must be active support staff.');
    }
    if (team != null &&
        users.single['code'] != UserRole.administrator.code &&
        (await db.query(
          'team_members',
          where: 'team_id=? AND user_id=?',
          whereArgs: [team, assignee],
        )).isEmpty) {
      throw const TicketFailure(
        'The assignee must belong to the selected team.',
      );
    }
  }

  Future<TicketOptions> options() => auth.authorizedTransaction((
    db,
    actor,
    grants,
  ) async {
    final categories = (await db.query(
      'categories',
      orderBy: 'name',
    )).map(TicketCategory.fromRow).toList();
    final allStaff =
        staff(actor) &&
        (grants.contains(Permissions.createOnBehalf) ||
            grants.contains(Permissions.assignTickets));
    final people = await db.rawQuery(
      'SELECT u.id,u.name,r.code FROM users u JOIN roles r ON r.id=u.role_id WHERE u.active=1 ${allStaff ? '' : 'AND u.id=?'} ORDER BY u.name,u.id',
      allStaff ? [] : [actor.id],
    );
    final members = await db.query('team_members');
    final map = <String, Set<String>>{};
    for (final member in members) {
      map
          .putIfAbsent(member['team_id'] as String, () => {})
          .add(member['user_id'] as String);
    }
    final teams = await db.rawQuery(
      'SELECT t.id,t.name FROM teams t WHERE t.active=1 ${actor.role == UserRole.administrator ? '' : 'AND EXISTS(SELECT 1 FROM team_members m WHERE m.team_id=t.id AND m.user_id=?)'} ORDER BY t.name',
      actor.role == UserRole.administrator ? [] : [actor.id],
    );
    return TicketOptions(
      categories: categories,
      people: people
          .map(
            (row) => TicketPerson(
              row['id'] as String,
              row['name'] as String,
              row['code'] as String,
            ),
          )
          .toList(),
      staff: allStaff
          ? (await db.rawQuery(
                  "SELECT u.id,u.name,r.code FROM users u JOIN roles r ON r.id=u.role_id WHERE u.active=1 AND r.code IN('administrator','support_agent') ORDER BY u.name,u.id",
                ))
                .map(
                  (row) => TicketPerson(
                    row['id'] as String,
                    row['name'] as String,
                    row['code'] as String,
                  ),
                )
                .toList()
          : [],
      teams: staff(actor)
          ? teams
                .map(
                  (row) =>
                      TicketTeam(row['id'] as String, row['name'] as String),
                )
                .toList()
          : [],
      members: allStaff
          ? {
              for (final team in teams)
                team['id'] as String: map[team['id']] ?? <String>{},
            }
          : {},
    );
  });
  Future<TicketPage> list(TicketQuery query) => auth.authorizedTransaction((
    db,
    actor,
    grants,
  ) async {
    final visibility = scope(actor, grants),
        where = <String>[visibility.$1],
        args = <Object?>[...visibility.$2];
    if (query.page < 0) throw const TicketFailure('Invalid page.');
    if (query.search.trim().isNotEmpty) {
      where.add(
        "(t.reference LIKE ? ESCAPE '\\' OR t.title LIKE ? ESCAPE '\\')",
      );
      final term =
          '%${query.search.trim().replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_')}%';
      args.addAll([term, term]);
    }
    for (final item in {
      'status': query.status?.code,
      'priority': query.priority?.code,
      'category_id': query.categoryId,
      'type': query.type?.code,
      'assignee_id': query.assigneeId,
    }.entries) {
      if (item.value != null) {
        where.add('t.${item.key}=?');
        args.add(item.value);
      }
    }
    if (query.view == 'mine') {
      where.add('t.requester_id=?');
      args.add(actor.id);
    } else if (query.view == 'assigned') {
      if (!staff(actor)) {
        throw const TicketFailure('This view is for support staff.');
      }
      where.add('t.assignee_id=?');
      args.add(actor.id);
    } else if (query.view != 'all')
      throw const TicketFailure('Invalid ticket view.');
    final order = switch (query.sort) {
      'created' => 't.created_at DESC',
      'priority' =>
        "CASE t.priority WHEN 'critical' THEN 0 WHEN 'high' THEN 1 WHEN 'medium' THEN 2 ELSE 3 END",
      'status' =>
        "CASE t.status WHEN 'open' THEN 0 WHEN 'in_progress' THEN 1 WHEN 'pending' THEN 2 WHEN 'resolved' THEN 3 WHEN 'closed' THEN 4 ELSE 5 END",
      _ => 't.updated_at DESC',
    };
    final filter = where.join(' AND '),
        total =
            (await db.rawQuery(
                  'SELECT count(*) n FROM tickets t WHERE $filter',
                  args,
                )).single['n']
                as int;
    final rows = await db.rawQuery(
      '$select WHERE $filter ORDER BY $order,t.id LIMIT ? OFFSET ?',
      [...args, TicketRules.pageSize, query.page * TicketRules.pageSize],
    );
    return TicketPage(rows.map(Ticket.fromRow).toList(), total);
  });
  Future<TicketDetail> detail(String id) => auth.authorizedTransaction((
    db,
    actor,
    grants,
  ) async {
    final ticket = await visible(db, actor, grants, id),
        internal = await staffAccess(db, actor, grants, ticket);
    final visibility = internal ? '' : " AND x.visibility='public'";
    final comments = await db.rawQuery(
      'SELECT x.*,u.name author_name FROM comments x JOIN users u ON u.id=x.author_id WHERE x.ticket_id=?$visibility ORDER BY x.created_at,x.id',
      [id],
    );
    final events = await db.rawQuery(
      'SELECT x.*,u.name actor_name FROM ticket_activity x LEFT JOIN users u ON u.id=x.actor_id WHERE x.ticket_id=?$visibility ORDER BY x.occurred_at,x.id',
      [id],
    );
    final files = await db.rawQuery(
      "SELECT x.id,x.comment_id,x.original_name,x.visibility,x.mime_type,x.byte_size FROM attachments x WHERE x.ticket_id=? AND x.state='ready'$visibility ORDER BY x.created_at,x.id",
      [id],
    );
    final sla = (await db.query(
      'ticket_sla',
      where: 'ticket_id=?',
      whereArgs: [id],
    )).single;
    return TicketDetail(
      ticket,
      comments.map(TicketComment.fromRow).toList(),
      events.map(TicketActivity.fromRow).toList(),
      files.map(TicketAttachment.fromRow).toList(),
      sla['pending_resume_status'] as String?,
      staff: internal,
    );
  });
  Future<Ticket> create({
    required String title,
    required String description,
    required TicketType type,
    required String categoryId,
    TicketPriority priority = TicketPriority.medium,
    String? requesterId,
    String? assigneeId,
    String? teamId,
  }) => _write((db, actor, grants) async {
    final subject = _text(title, 200, 'Title'),
        body = _text(description, 20000, 'Description'),
        requester = requesterId ?? actor.id;
    if (requester != actor.id) {
      if (!staff(actor)) {
        throw const TicketFailure('Requester identity cannot be changed.');
      }
      permission(grants, Permissions.createOnBehalf);
    } else {
      permission(
        grants,
        type == TicketType.internalIt
            ? Permissions.createInternal
            : Permissions.createCustomer,
      );
    }
    final people = await db.rawQuery(
      'SELECT r.code FROM users u JOIN roles r ON r.id=u.role_id WHERE u.id=? AND u.active=1',
      [requester],
    );
    if (people.isEmpty) {
      throw const TicketFailure('Choose an active requester.');
    }
    final requesterRole = people.single['code'];
    if ((requesterRole == 'employee' && type != TicketType.internalIt) ||
        (requesterRole == 'customer' && type != TicketType.customerSupport)) {
      throw const TicketFailure('Ticket type does not match the requester.');
    }
    if (!staff(actor) && (assigneeId != null || teamId != null)) {
      throw const TicketFailure('Assignment is reserved for support staff.');
    }
    final category = await _category(db, categoryId, type);
    var team = teamId ?? category.defaultTeamId, assignee = assigneeId;
    if (actor.role == UserRole.supportAgent) {
      if (team != null &&
          (await db.query(
            'team_members',
            where: 'team_id=? AND user_id=?',
            whereArgs: [team, actor.id],
          )).isEmpty) {
        if (teamId != null) {
          throw const TicketFailure('Choose an authorized team.');
        }
        team = null;
      }
      if (team == null) {
        if (assignee != null && assignee != actor.id) {
          throw const TicketFailure(
            'Unscoped assignment is limited to yourself.',
          );
        }
        permission(grants, Permissions.assignTickets);
        assignee = actor.id;
      }
    }
    if (assigneeId != null) permission(grants, Permissions.assignTickets);
    await _assignment(db, assignee, team);
    final sequence =
        (await db.query(
              'ticket_sequences',
              where: 'scope=?',
              whereArgs: ['local'],
            )).single['next_value']
            as int;
    await db.update(
      'ticket_sequences',
      {'next_value': sequence + 1},
      where: 'scope=?',
      whereArgs: ['local'],
    );
    final id = const Uuid().v4(), stamp = now;
    await db.insert('tickets', {
      'id': id,
      'reference': 'TCK-L-${sequence.toString().padLeft(6, '0')}',
      'title': subject,
      'description': body,
      'type': type.code,
      'category_id': categoryId,
      'priority': priority.code,
      'requester_id': requester,
      'creator_id': actor.id,
      'assignee_id': assignee,
      'team_id': team,
      'status': 'open',
      'version': 1,
      'created_at': stamp,
      'updated_at': stamp,
    });
    await db.insert('ticket_sla', {
      'ticket_id': id,
      'created_at': stamp,
      'cycle': 1,
      'cycle_started_at': stamp,
    });
    await db.insert('sla_cycles', {
      'id': const Uuid().v4(),
      'ticket_id': id,
      'cycle': 1,
      'started_at': stamp,
    });
    final ticket = Ticket.fromRow(
      (await db.rawQuery('$select WHERE t.id=?', [id])).single,
    );
    await activity(
      db,
      ticket,
      actor,
      'created',
      'Ticket created',
      values: {
        'reference': ticket.reference,
        'priority': priority.code,
        'requester_id': requester,
        'creator_id': actor.id,
        'priority_requested': !staff(actor),
      },
    );
    if (assignee != null) {
      await activity(
        db,
        ticket,
        actor,
        'assigned',
        'Initial assignment recorded',
        values: {'assignee_id': assignee, 'team_id': team},
      );
    }
    AppLogger.log(LogCategory.success, 'Ticket created: ${ticket.reference}');
    return ticket;
  });
  Future<void> edit(
    String id,
    int version, {
    required String title,
    required String description,
    required String categoryId,
    required TicketPriority priority,
  }) => _write((db, actor, grants) async {
    final ticket = await visible(db, actor, grants, id, version: version);
    active(ticket);
    await _staffAction(db, actor, grants, ticket, Permissions.editTickets);
    final subject = _text(title, 200, 'Title'),
        body = _text(description, 20000, 'Description');
    if (categoryId != ticket.categoryId) {
      permission(grants, Permissions.changeCategory);
      await _category(db, categoryId, ticket.type);
    }
    if (priority != ticket.priority) {
      permission(grants, Permissions.changePriority);
    }
    await bump(db, ticket, {
      'title': subject,
      'description': body,
      'category_id': categoryId,
      'priority': priority.code,
    });
    await activity(db, ticket, actor, 'edited', 'Ticket details updated');
    if (categoryId != ticket.categoryId) {
      await activity(
        db,
        ticket,
        actor,
        'category_changed',
        'Category changed',
        old: {'category_id': ticket.categoryId},
        values: {'category_id': categoryId},
      );
    }
    if (priority != ticket.priority) {
      await activity(
        db,
        ticket,
        actor,
        'priority_changed',
        'Priority: ${ticket.priority.label} → ${priority.label}',
        old: {'priority': ticket.priority.code},
        values: {'priority': priority.code},
      );
    }
    AppLogger.log(LogCategory.db, 'Ticket updated');
  });
  Future<void> assign(
    String id,
    int version, {
    String? assigneeId,
    String? teamId,
    bool addToTeam = false,
  }) => _write((db, actor, grants) async {
    final ticket = await visible(db, actor, grants, id, version: version);
    active(ticket);
    await _staffAction(db, actor, grants, ticket, Permissions.assignTickets);
    if (actor.role != UserRole.administrator) {
      if (teamId != ticket.teamId &&
          (teamId == null ||
              (await db.query(
                'team_members',
                where: 'team_id=? AND user_id=?',
                whereArgs: [teamId, actor.id],
              )).isEmpty)) {
        throw const TicketFailure('Choose an authorized team.');
      }
      if (teamId == null && assigneeId != actor.id) {
        throw const TicketFailure(
          'Unscoped assignment is limited to yourself.',
        );
      }
    }
    if (addToTeam) {
      permission(grants, Permissions.manageUsers);
      if (actor.role != UserRole.administrator ||
          teamId == null ||
          assigneeId == null) {
        throw const TicketFailure(
          'Administrator team membership approval is required.',
        );
      }
      await _assignment(db, assigneeId, null);
      await _assignment(db, null, teamId);
      await db.insert('team_members', {
        'team_id': teamId,
        'user_id': assigneeId,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      await db.insert('security_audit', {
        'id': const Uuid().v4(),
        'action': 'team_member_added',
        'actor_id': actor.id,
        'target_user_id': assigneeId,
        'occurred_at': now,
        'metadata_json': jsonEncode({'team_id': teamId}),
      });
    }
    await _assignment(db, assigneeId, teamId);
    await bump(db, ticket, {'assignee_id': assigneeId, 'team_id': teamId});
    await activity(
      db,
      ticket,
      actor,
      'assigned',
      'Assignment changed',
      old: {'assignee_id': ticket.assigneeId, 'team_id': ticket.teamId},
      values: {'assignee_id': assigneeId, 'team_id': teamId},
    );
    AppLogger.log(LogCategory.info, 'Ticket assignment changed');
  });
  Future<void> setTeamMember(String teamId, String userId, bool member) =>
      auth.authorizedTransaction((db, actor, grants) async {
        permission(grants, Permissions.manageUsers);
        if (actor.role != UserRole.administrator) {
          throw const TicketFailure('This action is not permitted.');
        }
        await _assignment(db, userId, null);
        if ((await db.query(
          'teams',
          where: 'id=? AND active=1',
          whereArgs: [teamId],
        )).isEmpty) {
          throw const TicketFailure('Choose an active team.');
        }
        if (member) {
          await db.insert('team_members', {
            'team_id': teamId,
            'user_id': userId,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        } else {
          await db.delete(
            'team_members',
            where: 'team_id=? AND user_id=?',
            whereArgs: [teamId, userId],
          );
        }
        await db.insert('security_audit', {
          'id': const Uuid().v4(),
          'action': member ? 'team_member_added' : 'team_member_removed',
          'actor_id': actor.id,
          'target_user_id': userId,
          'occurred_at': now,
          'metadata_json': jsonEncode({'team_id': teamId}),
        });
      });
  Future<void> _endPause(Transaction db, String id) async {
    await db.update(
      'sla_pauses',
      {'ended_at': now},
      where: 'ticket_id=? AND ended_at IS NULL',
      whereArgs: [id],
    );
    await db.update(
      'ticket_sla',
      {
        'pending_started_at': null,
        'pending_resume_status': null,
        'pending_reason': null,
      },
      where: 'ticket_id=?',
      whereArgs: [id],
    );
  }

  Future<void> transition(
    String id,
    int version,
    TicketStatus next, {
    String reason = '',
    bool awaitingRequester = true,
  }) => _write((db, actor, grants) async {
    final ticket = await visible(db, actor, grants, id, version: version);
    if (!TicketRules.transitions[ticket.status]!.contains(next)) {
      throw const TicketFailure('That status transition is not allowed.');
    }
    final reopening =
        next == TicketStatus.open && TicketRules.terminal(ticket.status);
    final isStaff = await staffAccess(db, actor, grants, ticket);
    if (reopening) {
      _text(reason, 2000, 'Reopening reason');
      if (ticket.status == TicketStatus.resolved) {
        if (ticket.resolvedAt == null ||
            _clock().difference(ticket.resolvedAt!) >
                TicketRules.reopenWindow) {
          throw const TicketFailure(
            'The seven-day reopening window has ended.',
          );
        }
        if (actor.id != ticket.requesterId && !isStaff) {
          throw const TicketFailure(TicketLabels.unavailable);
        }
        permission(
          grants,
          actor.id == ticket.requesterId
              ? Permissions.replyOwn
              : Permissions.updateTickets,
        );
      } else {
        if (actor.role != UserRole.administrator || !isStaff) {
          throw const TicketFailure('Administrator correction is required.');
        }
        permission(grants, Permissions.updateTickets);
      }
    } else {
      await _staffAction(
        db,
        actor,
        grants,
        ticket,
        next == TicketStatus.resolved
            ? Permissions.resolveTickets
            : Permissions.updateTickets,
      );
      if ({
        TicketStatus.pending,
        TicketStatus.resolved,
        TicketStatus.cancelled,
      }.contains(next)) {
        _text(reason, 2000, 'Reason / resolution summary');
      }
    }
    final changes = <String, Object?>{'status': next.code};
    final sla = (await db.query(
      'ticket_sla',
      where: 'ticket_id=?',
      whereArgs: [id],
    )).single;
    if (ticket.status == TicketStatus.pending) await _endPause(db, id);
    if (next == TicketStatus.pending) {
      await db.update(
        'ticket_sla',
        {
          'pending_started_at': now,
          'pending_resume_status': ticket.status.code,
          'pending_reason': reason.trim(),
        },
        where: 'ticket_id=?',
        whereArgs: [id],
      );
      await db.insert('sla_pauses', {
        'id': const Uuid().v4(),
        'ticket_id': id,
        'cycle': sla['cycle'],
        'started_at': now,
        'reason': awaitingRequester ? 'awaiting_requester' : 'other',
      });
    }
    if (next == TicketStatus.resolved) {
      changes['resolved_at'] = now;
      await db.update(
        'ticket_sla',
        {'resolved_at': now},
        where: 'ticket_id=?',
        whereArgs: [id],
      );
    }
    if (next == TicketStatus.closed) changes['closed_at'] = now;
    if (next == TicketStatus.cancelled) changes['cancelled_at'] = now;
    if (TicketRules.terminal(next)) {
      await db.update(
        'sla_cycles',
        {
          'resolved_at': next == TicketStatus.resolved
              ? now
              : sla['resolved_at'],
          'ended_at': now,
          'end_status': next.code,
        },
        where: 'ticket_id=? AND cycle=?',
        whereArgs: [id, sla['cycle']],
      );
    }
    if (reopening) {
      changes.addAll({
        'resolved_at': null,
        'closed_at': null,
        'cancelled_at': null,
        'reopened_at': now,
      });
      final cycle = (sla['cycle'] as int) + 1;
      await db.update(
        'ticket_sla',
        {'cycle': cycle, 'cycle_started_at': now, 'resolved_at': null},
        where: 'ticket_id=?',
        whereArgs: [id],
      );
      await db.insert('sla_cycles', {
        'id': const Uuid().v4(),
        'ticket_id': id,
        'cycle': cycle,
        'started_at': now,
        'first_response_at': sla['first_response_at'],
      });
    }
    await bump(db, ticket, changes);
    final action = reopening
        ? 'reopened'
        : switch (next) {
            TicketStatus.resolved => 'resolved',
            TicketStatus.closed => 'closed',
            TicketStatus.cancelled => 'cancelled',
            _ => 'status_changed',
          };
    await activity(
      db,
      ticket,
      actor,
      action,
      '${ticket.status.label} → ${next.label}${reason.trim().isEmpty ? '' : ': ${reason.trim()}'}',
      old: {
        'status': ticket.status.code,
        'resolved_at': ticket.resolvedAt?.toIso8601String(),
      },
      values: {'status': next.code, 'reason': reason.trim()},
    );
    AppLogger.log(LogCategory.info, 'Ticket status changed');
  });
  Future<String> reply(
    String id,
    int version,
    String body, {
    bool internal = false,
  }) => _write((db, actor, grants) async {
    final ticket = await visible(db, actor, grants, id, version: version);
    active(ticket);
    final isStaff = await staffAccess(db, actor, grants, ticket);
    if (internal) {
      await _staffAction(db, actor, grants, ticket, Permissions.internalNotes);
    } else {
      permission(
        grants,
        isStaff ? Permissions.respondTickets : Permissions.replyOwn,
      );
      if (!isStaff && ticket.requesterId != actor.id) {
        throw const TicketFailure(TicketLabels.unavailable);
      }
    }
    final text = _text(body, 20000, 'Reply'), commentId = const Uuid().v4();
    await db.insert('comments', {
      'id': commentId,
      'ticket_id': id,
      'author_id': actor.id,
      'body': text,
      'visibility': internal ? 'internal' : 'public',
      'created_at': now,
      'updated_at': now,
    });
    final changes = <String, Object?>{};
    if (!internal &&
        actor.id == ticket.requesterId &&
        ticket.status == TicketStatus.pending) {
      final sla = (await db.query(
        'ticket_sla',
        where: 'ticket_id=?',
        whereArgs: [id],
      )).single;
      final resumed = sla['pending_resume_status'] == 'in_progress'
          ? 'in_progress'
          : 'open';
      changes['status'] = resumed;
      await _endPause(db, id);
      await activity(
        db,
        ticket,
        actor,
        'status_changed',
        'Requester reply resumed the ticket',
        old: {'status': 'pending'},
        values: {'status': resumed},
      );
    }
    if (!internal && isStaff && actor.id != ticket.requesterId) {
      await db.rawUpdate(
        'UPDATE ticket_sla SET first_response_at=COALESCE(first_response_at,?) WHERE ticket_id=?',
        [now, id],
      );
      await db.rawUpdate(
        'UPDATE sla_cycles SET first_response_at=COALESCE(first_response_at,?) WHERE ticket_id=? AND cycle=(SELECT cycle FROM ticket_sla WHERE ticket_id=?)',
        [now, id, id],
      );
    }
    await bump(db, ticket, changes);
    await activity(
      db,
      ticket,
      actor,
      internal ? 'internal_note' : 'reply_added',
      internal ? 'Internal note added' : 'Public reply added',
      visibility: internal ? 'internal' : 'public',
      values: {'comment_id': commentId},
    );
    AppLogger.log(
      LogCategory.info,
      internal ? 'Internal note added' : 'Public reply added',
    );
    return commentId;
  });
}
