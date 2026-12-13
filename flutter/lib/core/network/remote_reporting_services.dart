import '../models/ticket.dart';
import '../services/administration_service.dart';
import '../services/attachment_service.dart';
import '../services/password_service.dart';
import '../services/report_service.dart';
import '../services/storage_policy.dart';
import '../services/ticket_service.dart';
import 'api_client.dart';

Map<String, String> reportQuery(ReportFilter filter) => {
  if (filter.from != null) 'from': filter.from!.toUtc().toIso8601String(),
  if (filter.until != null) 'until': filter.until!.toUtc().toIso8601String(),
  if (filter.type != null) 'type': filter.type!,
  if (filter.categoryId != null) 'category_id': filter.categoryId!,
  if (filter.status != null) 'status': filter.status!,
  if (filter.priority != null) 'priority': filter.priority!,
  if (filter.assigneeId != null) 'assignee_id': filter.assigneeId!,
};

class RemoteReportService extends ReportService {
  RemoteReportService(TicketService tickets, this.api) : super(tickets);
  final ApiClient api;
  @override
  Future<ReportData> load(ReportFilter filter, {bool dashboard = false}) async {
    final response =
        await api.request(
              'GET',
              dashboard ? 'dashboard' : 'reports',
              query: dashboard ? null : reportQuery(filter),
            )
            as Map;
    List<GroupCount> groups(String key) => (response[key] as List)
        .map((row) => GroupCount(row['label'] as String, row['count'] as int))
        .toList();
    return ReportData(
      total: response['total'] as int,
      unassigned: response['unassigned'] as int,
      status: groups('status'),
      priority: groups('priority'),
      categories: groups('categories'),
      created: groups('created'),
      resolved: groups('resolved'),
      workload: groups('workload'),
      averageHours: (response['average_hours'] as num?)?.toDouble(),
      resolutionSamples: response['resolution_samples'] as int,
      recent: (response['recent'] as List)
          .map(
            (row) => (
              row['ticket_id'] as String,
              row['description'] as String,
              row['actor_name'] as String? ?? 'System',
              DateTime.parse(row['occurred_at'] as String),
            ),
          )
          .toList(),
    );
  }

  @override
  Future<List<int>> csv(ReportFilter filter) =>
      api.bytes('GET', 'reports/export', query: reportQuery(filter));
}

class RemoteAdministrationService extends AdministrationService {
  RemoteAdministrationService(
    TicketService tickets,
    AttachmentService files,
    this.api,
  ) : super(tickets, files);
  final ApiClient api;
  @override
  Future<AdministrationData> load() async {
    final response = await api.request('GET', 'administration') as Map;
    return AdministrationData(
      (response['categories'] as List)
          .map(
            (row) => TicketCategory.fromRow({
              ...Map<String, Object?>.from(row as Map),
              'active': row['active'] == true || row['active'] == 1 ? 1 : 0,
            }),
          )
          .toList(),
      (response['teams'] as List)
          .map(
            (row) => ManagedTeam(
              row['id'] as String,
              row['name'] as String,
              row['active'] == true || row['active'] == 1,
              (row['members'] as List).cast<String>().toSet(),
            ),
          )
          .toList(),
      (response['staff'] as List)
          .map(
            (row) => TicketPerson(
              row['id'] as String,
              row['name'] as String,
              row['role'] as String,
            ),
          )
          .toList(),
      const StoragePolicy(),
    );
  }

  @override
  Future<void> category({
    String? id,
    required String name,
    required String type,
    required bool active,
    String? defaultTeam,
  }) async {
    await api.request(
      id == null ? 'POST' : 'PATCH',
      id == null ? 'categories' : 'categories/$id',
      body: {
        'name': name,
        'type': type,
        'active': active,
        'default_team_id': defaultTeam,
      },
    );
    tickets.changed();
  }

  @override
  Future<void> team({
    String? id,
    required String name,
    required bool active,
    required Set<String> members,
  }) async {
    await api.request(
      id == null ? 'POST' : 'PATCH',
      id == null ? 'teams' : 'teams/$id',
      body: {'name': name, 'active': active, 'members': members.toList()},
    );
    tickets.changed();
  }

  @override
  Future<void> policy(StoragePolicy policy) async => throw const AccountFailure(
    'Local storage policy is unavailable in server mode.',
  );
}
