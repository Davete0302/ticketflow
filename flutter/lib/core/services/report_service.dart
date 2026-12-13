import 'dart:convert';
import '../constants/auth_constants.dart';
import '../models/user.dart';
import 'password_service.dart';
import 'ticket_service.dart';

class ReportFilter {
  const ReportFilter({
    this.from,
    this.until,
    this.type,
    this.categoryId,
    this.status,
    this.priority,
    this.assigneeId,
  });
  final DateTime? from, until;
  final String? type, categoryId, status, priority, assigneeId;
  factory ReportFilter.days(
    DateTime from,
    DateTime through, {
    String? type,
    String? categoryId,
    String? status,
    String? priority,
    String? assigneeId,
  }) => ReportFilter(
    from: DateTime.utc(
      from.year,
      from.month,
      from.day,
    ).subtract(const Duration(hours: 8)),
    until: DateTime.utc(
      through.year,
      through.month,
      through.day + 1,
    ).subtract(const Duration(hours: 8)),
    type: type,
    categoryId: categoryId,
    status: status,
    priority: priority,
    assigneeId: assigneeId,
  );
}

class GroupCount {
  const GroupCount(this.label, this.count);
  final String label;
  final int count;
}

class ReportData {
  const ReportData({
    required this.total,
    required this.unassigned,
    required this.status,
    required this.priority,
    required this.categories,
    required this.created,
    required this.resolved,
    required this.workload,
    required this.averageHours,
    required this.resolutionSamples,
    this.recent = const [],
  });
  final int total, unassigned, resolutionSamples;
  final double? averageHours;
  final List<GroupCount> status,
      priority,
      categories,
      created,
      resolved,
      workload;
  final List<(String, String, String, DateTime)> recent;
}

class ReportService {
  ReportService(this.tickets);
  final TicketService tickets;
  static const reportDays = 366;
  (String, List<Object?>) _where(
    User actor,
    Set<String> grants,
    ReportFilter filter, {
    bool dates = true,
  }) {
    final scope = tickets.scope(actor, grants),
        where = <String>[scope.$1],
        args = <Object?>[...scope.$2];
    if (scope.$1 == '0=1')
      throw const AccountFailure('Ticket reporting permission is required.');
    if (!tickets.staff(actor) && filter.assigneeId != null)
      throw const AccountFailure(
        'Agent filters are reserved for support staff.',
      );
    if (filter.from != null || filter.until != null) {
      if (filter.from == null ||
          filter.until == null ||
          !filter.until!.isAfter(filter.from!) ||
          filter.until!.difference(filter.from!) >
              const Duration(days: reportDays))
        throw const AccountFailure(
          'Choose a valid date range of at most 366 days.',
        );
      if (dates) {
        where.add('t.created_at>=? AND t.created_at<?');
        args.addAll([
          filter.from!.toUtc().toIso8601String(),
          filter.until!.toUtc().toIso8601String(),
        ]);
      }
    }
    for (final field in {
      'type': filter.type,
      'category_id': filter.categoryId,
      'status': filter.status,
      'priority': filter.priority,
      'assignee_id': filter.assigneeId,
    }.entries) {
      if (field.value != null) {
        where.add('t.${field.key}=?');
        args.add(field.value);
      }
    }
    return (where.join(' AND '), args);
  }

  Future<ReportData> load(
    ReportFilter filter, {
    bool dashboard = false,
  }) => tickets.auth.authorizedTransaction((db, actor, grants) async {
    if (!dashboard && (filter.from == null || filter.until == null))
      throw const AccountFailure('Select a bounded reporting date range.');
    final where = _where(actor, grants, filter);
    Future<List<GroupCount>> group(
      String label, {
      String joins = '',
      String? extra,
      String? order,
      String? key,
      bool top = false,
      int limit = 200,
    }) async {
      final rows = await db.rawQuery(
        'SELECT $label label,COUNT(*) n FROM tickets t $joins WHERE ${where.$1}${extra == null ? '' : ' AND $extra'} GROUP BY ${key ?? label} ORDER BY ${order ?? 'n DESC,label'} LIMIT ${top ? 11 : limit + 1}',
        where.$2,
      );
      if (!top && rows.length > limit)
        throw const AccountFailure(
          'Too many report groups. Narrow the filters.',
        );
      return rows
          .map(
            (row) => GroupCount(
              row['label']?.toString() ?? 'Unassigned',
              row['n'] as int,
            ),
          )
          .toList();
    }

    final totals = (await db.rawQuery(
      'SELECT COUNT(*) total,COALESCE(SUM(CASE WHEN t.assignee_id IS NULL THEN 1 ELSE 0 END),0) unassigned FROM tickets t WHERE ${where.$1}',
      where.$2,
    )).single;
    final total = totals['total'] as int,
        byStatus = await group('t.status'),
        byPriority = await group('t.priority');
    var categories = await group(
      "c.name || ' (' || c.ticket_type || ')'",
      key: 'c.id',
      joins: 'JOIN categories c ON c.id=t.category_id',
      top: dashboard,
    );
    if (dashboard && categories.length > 10) {
      categories = categories.take(10).toList();
      categories.add(
        GroupCount(
          'Other categories',
          total - categories.fold<int>(0, (n, g) => n + g.count),
        ),
      );
    }
    final created = dashboard
        ? <GroupCount>[]
        : await group(
            "strftime('%Y-%m-%d',t.created_at,'+8 hours')",
            order: 'label',
            limit: 366,
          );
    final work = dashboard
        ? <GroupCount>[]
        : await group(
            "COALESCE(a.name,'Unassigned')",
            key: 't.assignee_id',
            joins: 'LEFT JOIN users a ON a.id=t.assignee_id',
            extra: "t.status IN('open','in_progress','pending')",
          );
    var resolutionWhere = _where(actor, grants, filter, dates: false);
    if (filter.from != null)
      resolutionWhere = (
        '${resolutionWhere.$1} AND s.resolved_at>=? AND s.resolved_at<?',
        [
          ...resolutionWhere.$2,
          filter.from!.toUtc().toIso8601String(),
          filter.until!.toUtc().toIso8601String(),
        ],
      );
    final resolved = dashboard
        ? <Map<String, Object?>>[]
        : await db.rawQuery(
            "SELECT strftime('%Y-%m-%d',s.resolved_at,'+8 hours') label,COUNT(DISTINCT t.id) n FROM tickets t JOIN sla_cycles s ON s.ticket_id=t.id WHERE ${resolutionWhere.$1} AND s.resolved_at IS NOT NULL GROUP BY label ORDER BY label LIMIT 367",
            resolutionWhere.$2,
          );
    final average = dashboard
        ? null
        : (await db.rawQuery(
            'SELECT AVG((julianday(s.resolved_at)-julianday(s.started_at))*24.0) hours,COUNT(*) n FROM tickets t JOIN sla_cycles s ON s.ticket_id=t.id WHERE ${resolutionWhere.$1} AND s.resolved_at IS NOT NULL AND julianday(s.resolved_at)>=julianday(s.started_at)',
            resolutionWhere.$2,
          )).single;
    final recent = <(String, String, String, DateTime)>[];
    if (dashboard) {
      final staff = tickets.scope(actor, grants, staffOnly: true);
      final rows = await db.rawQuery(
        "SELECT x.ticket_id,x.description,x.occurred_at,u.name FROM ticket_activity x JOIN tickets t ON t.id=x.ticket_id LEFT JOIN users u ON u.id=x.actor_id WHERE ${where.$1} AND (x.visibility='public' OR (${staff.$1})) ORDER BY x.occurred_at DESC,x.id DESC LIMIT 20",
        [...where.$2, ...staff.$2],
      );
      recent.addAll(
        rows.map(
          (row) => (
            row['ticket_id'] as String,
            row['description'] as String,
            row['name'] as String? ?? 'System',
            DateTime.parse(row['occurred_at'] as String).toUtc(),
          ),
        ),
      );
    }
    return ReportData(
      total: total,
      unassigned: totals['unassigned'] as int,
      status: byStatus,
      priority: byPriority,
      categories: categories,
      created: created,
      resolved: resolved
          .map((row) => GroupCount(row['label'] as String, row['n'] as int))
          .toList(),
      workload: work,
      averageHours: (average?['hours'] as num?)?.toDouble(),
      resolutionSamples: average?['n'] as int? ?? 0,
      recent: recent,
    );
  });
  static String _cell(Object? value) {
    var text = value?.toString() ?? '';
    if (RegExp(r'^[\s]*[=+@-]').hasMatch(text) ||
        text.startsWith('\t') ||
        text.startsWith('\r'))
      text = "'$text";
    return '"${text.replaceAll('"', '""')}"';
  }

  Future<List<int>> csv(ReportFilter filter) async {
    // Always re-query with the current session; never export a cached provider result.
    final data = await load(filter);
    final rows = <List<Object?>>[
      [
        'TicketFlow report',
        'Asia/Manila; UTC timestamps; creation cohort except resolution history',
      ],
      ['Total tickets', data.total],
      ['Unassigned', data.unassigned],
      ['Average resolution cycle hours (Pending included)', data.averageHours],
      ['Valid resolution cycles', data.resolutionSamples],
      ['Section', 'Group', 'Count'],
    ];
    for (final section in {
      'Status': data.status,
      'Priority': data.priority,
      'Category': data.categories,
      'Created per day': data.created,
      'Resolved per day': data.resolved,
      'Active cohort workload': data.workload,
    }.entries) {
      for (final group in section.value) {
        rows.add([section.key, group.label, group.count]);
      }
    }
    return utf8.encode(
      '\uFEFF${rows.map((row) => row.map(_cell).join(',')).join('\r\n')}\r\n',
    );
  }
}
