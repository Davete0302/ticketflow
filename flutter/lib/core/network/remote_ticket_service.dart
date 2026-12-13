import '../constants/app_constants.dart';
import 'dart:async';
import '../constants/ticket_constants.dart';
import '../models/ticket.dart';
import '../services/auth_service.dart';
import '../services/ticket_service.dart';
import 'api_client.dart';

class RemoteTicketService extends TicketService {
  RemoteTicketService(AuthService auth, this.api) : super(auth) {
    api.liveRevision.addListener(_liveChanged);
  }
  Timer? _liveRefresh;
  void _liveChanged() {
    if ({'notifications', 'knowledge', 'ai'}.contains(api.liveResource)) return;
    _liveRefresh?.cancel();
    if (api.liveResource == 'access') {
      changed();
      return;
    }
    _liveRefresh = Timer(const Duration(milliseconds: 250), changed);
  }

  final ApiClient api;
  Ticket _ticket(dynamic response) => Ticket.fromRow(
    Map<String, Object?>.from((response as Map)['data'] as Map),
  );
  Future<void> _command(
    String id,
    String command,
    Map<String, Object?> body,
  ) async {
    await api.request('POST', 'tickets/$id/$command', body: body);
    changed();
  }

  @override
  Future<TicketOptions> options() async {
    final response = await api.request('GET', 'tickets/options') as Map;
    TicketPerson person(dynamic row) => TicketPerson(
      row['id'] as String,
      row['name'] as String,
      row['role'] as String,
    );
    return TicketOptions(
      categories: (response['categories'] as List)
          .map(
            (row) => TicketCategory.fromRow({
              ...Map<String, Object?>.from(row as Map),
              'active': row['active'] == true || row['active'] == 1 ? 1 : 0,
            }),
          )
          .toList(),
      people: (response['people'] as List).map(person).toList(),
      staff: (response['staff'] as List).map(person).toList(),
      teams: (response['teams'] as List)
          .map((row) => TicketTeam(row['id'] as String, row['name'] as String))
          .toList(),
      members: {
        for (final entry in (response['members'] as Map).entries)
          entry.key as String: (entry.value as List).cast<String>().toSet(),
      },
    );
  }

  @override
  Future<TicketPage> list(TicketQuery query) async {
    final response =
        await api.request(
              'GET',
              'tickets',
              query: {
                'page': '${query.page}',
                'view': query.view,
                'sort': query.sort,
                'search': query.search,
                if (query.status != null) 'status': query.status!.code,
                if (query.priority != null) 'priority': query.priority!.code,
                if (query.type != null) 'type': query.type!.code,
                if (query.categoryId != null) 'category_id': query.categoryId!,
                if (query.assigneeId != null) 'assignee_id': query.assigneeId!,
              },
            )
            as Map;
    return TicketPage(
      (response['tickets'] as List)
          .map((row) => Ticket.fromRow(Map<String, Object?>.from(row as Map)))
          .toList(),
      response['total'] as int,
    );
  }

  @override
  Future<TicketDetail> detail(String id) async {
    final response = await api.request('GET', 'tickets/$id') as Map;
    return TicketDetail(
      Ticket.fromRow(Map<String, Object?>.from(response['ticket'] as Map)),
      (response['comments'] as List)
          .map(
            (row) =>
                TicketComment.fromRow(Map<String, Object?>.from(row as Map)),
          )
          .toList(),
      (response['activity'] as List)
          .map(
            (row) =>
                TicketActivity.fromRow(Map<String, Object?>.from(row as Map)),
          )
          .toList(),
      (response['attachments'] as List)
          .map(
            (row) =>
                TicketAttachment.fromRow(Map<String, Object?>.from(row as Map)),
          )
          .toList(),
      response['pending_resume_status'] as String?,
      staff: response['staff'] as bool,
    );
  }

  @override
  Future<Ticket> create({
    required String title,
    required String description,
    required TicketType type,
    required String categoryId,
    TicketPriority priority = TicketPriority.medium,
    String? requesterId,
    String? assigneeId,
    String? teamId,
  }) async {
    final ticket = _ticket(
      await api.request(
        'POST',
        'tickets',
        body: {
          'title': title,
          'description': description,
          'type': type.code,
          'category_id': categoryId,
          'priority': priority.code,
          if (requesterId != null) 'requester_id': requesterId,
          if (assigneeId != null) 'assignee_id': assigneeId,
          if (teamId != null) 'team_id': teamId,
        },
      ),
    );
    changed();
    return ticket;
  }

  @override
  Future<void> edit(
    String id,
    int version, {
    required String title,
    required String description,
    required String categoryId,
    required TicketPriority priority,
  }) async {
    await api.request(
      'PATCH',
      'tickets/$id',
      body: {
        'version': version,
        'title': title,
        'description': description,
        'category_id': categoryId,
        'priority': priority.code,
      },
    );
    changed();
  }

  @override
  Future<void> assign(
    String id,
    int version, {
    String? assigneeId,
    String? teamId,
    bool addToTeam = false,
  }) => _command(id, 'assignment', {
    'version': version,
    'assignee_id': assigneeId,
    'team_id': teamId,
    'add_to_team': addToTeam,
  });
  @override
  Future<void> transition(
    String id,
    int version,
    TicketStatus next, {
    String reason = '',
    bool awaitingRequester = true,
  }) => _command(id, 'transition', {
    'version': version,
    'status': next.code,
    'reason': reason,
    'awaiting_requester': awaitingRequester,
  });
  @override
  Future<String> reply(
    String id,
    int version,
    String body, {
    bool internal = false,
  }) async {
    final response =
        await api.request(
              'POST',
              'tickets/$id/comments',
              body: {'version': version, 'body': body, 'internal': internal},
            )
            as Map;
    changed();
    return response['comment_id'] as String;
  }

  @override
  Future<void> setTeamMember(String teamId, String userId, bool member) async {
    final state = await api.request('GET', 'administration') as Map,
        team =
            (state['teams'] as List).firstWhere((row) => row['id'] == teamId)
                as Map,
        members = (team['members'] as List).cast<String>().toSet();
    if (member) {
      members.add(userId);
    } else {
      members.remove(userId);
    }
    await api.request(
      'PATCH',
      'teams/$teamId',
      body: {
        'name': team['name'],
        'active': team['active'] == true || team['active'] == 1,
        'members': members.toList(),
      },
    );
    changed();
  }
}
