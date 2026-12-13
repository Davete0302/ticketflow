import 'base_model.dart';
import '../constants/app_constants.dart';
import '../constants/ticket_constants.dart';

class Ticket extends BaseModel {
  Ticket.fromRow(Map<String, Object?> row)
    : reference = BaseModel.requiredString(row, 'reference'),
      title = BaseModel.requiredString(row, 'title'),
      description = BaseModel.requiredString(row, 'description'),
      type = TicketType.parse(BaseModel.requiredString(row, 'type')),
      categoryId = BaseModel.requiredString(row, 'category_id'),
      priority = TicketPriority.values.byName(row['priority'] as String),
      status = TicketStatus.values.firstWhere(
        (status) => status.code == row['status'],
      ),
      requesterId = BaseModel.requiredString(row, 'requester_id'),
      creatorId = BaseModel.requiredString(row, 'creator_id'),
      assigneeId = row['assignee_id'] as String?,
      teamId = row['team_id'] as String?,
      version = row['version'] as int,
      resolvedAt = row['resolved_at'] == null
          ? null
          : BaseModel.requiredTimestamp(row, 'resolved_at'),
      requesterName = row['requester_name'] as String? ?? '',
      creatorName = row['creator_name'] as String? ?? '',
      assigneeName = row['assignee_name'] as String?,
      categoryName = row['category_name'] as String? ?? '',
      teamName = row['team_name'] as String?,
      serverSla = (row['sla'] as Map?)?.cast<String, dynamic>(),
      super(
        id: BaseModel.requiredString(row, 'id'),
        createdAt: BaseModel.requiredTimestamp(row, 'created_at'),
        updatedAt: BaseModel.requiredTimestamp(row, 'updated_at'),
      );
  final String reference,
      title,
      description,
      categoryId,
      requesterId,
      creatorId,
      categoryName,
      requesterName,
      creatorName;
  final String? assigneeId, teamId, assigneeName, teamName;
  final TicketType type;
  final TicketPriority priority;
  final TicketStatus status;
  final int version;
  final DateTime? resolvedAt;
  final Map<String, dynamic>? serverSla;
  @override
  Map<String, Object?> toJson() => {
    ...super.toJson(),
    'reference': reference,
    'title': title,
    'description': description,
    'type': type.code,
    'category_id': categoryId,
    'priority': priority.code,
    'status': status.code,
    'requester_id': requesterId,
    'creator_id': creatorId,
    'assignee_id': assigneeId,
    'team_id': teamId,
    'version': version,
    'resolved_at': resolvedAt?.toIso8601String(),
  };
}

class TicketCategory {
  TicketCategory.fromRow(Map<String, Object?> row)
    : id = BaseModel.requiredString(row, 'id'),
      name = BaseModel.requiredString(row, 'name'),
      type = BaseModel.requiredString(row, 'ticket_type'),
      defaultTeamId = row['default_team_id'] as String?,
      active = row['active'] == 1;
  final String id, name, type;
  final String? defaultTeamId;
  final bool active;
  bool supports(TicketType value) => type == 'both' || type == value.code;
}

class TicketPerson {
  const TicketPerson(this.id, this.name, this.role);
  final String id, name, role;
}

class TicketTeam {
  const TicketTeam(this.id, this.name);
  final String id, name;
}

class TicketOptions {
  const TicketOptions({
    this.categories = const [],
    this.people = const [],
    this.staff = const [],
    this.teams = const [],
    this.members = const {},
  });
  final List<TicketCategory> categories;
  final List<TicketPerson> people, staff;
  final List<TicketTeam> teams;
  final Map<String, Set<String>> members;
}

class TicketComment {
  TicketComment.fromRow(Map<String, Object?> row)
    : id = BaseModel.requiredString(row, 'id'),
      author = BaseModel.requiredString(row, 'author_name'),
      body = BaseModel.requiredString(row, 'body'),
      visibility = BaseModel.requiredString(row, 'visibility'),
      createdAt = BaseModel.requiredTimestamp(row, 'created_at');
  final String id, author, body, visibility;
  final DateTime createdAt;
}

class TicketActivity {
  TicketActivity.fromRow(Map<String, Object?> row)
    : description = BaseModel.requiredString(row, 'description'),
      actor = row['actor_name'] as String? ?? 'System',
      visibility = BaseModel.requiredString(row, 'visibility'),
      occurredAt = BaseModel.requiredTimestamp(row, 'occurred_at');
  final String description, actor, visibility;
  final DateTime occurredAt;
}

class TicketAttachment {
  TicketAttachment.fromRow(Map<String, Object?> row)
    : id = BaseModel.requiredString(row, 'id'),
      name = BaseModel.requiredString(row, 'original_name'),
      visibility = BaseModel.requiredString(row, 'visibility'),
      mimeType = BaseModel.requiredString(row, 'mime_type'),
      size = row['byte_size'] as int,
      commentId = row['comment_id'] as String?;
  final String id, name, visibility, mimeType;
  final int size;
  final String? commentId;
}

class TicketDetail {
  const TicketDetail(
    this.ticket,
    this.comments,
    this.activity,
    this.attachments,
    this.pendingResumeStatus, {
    required this.staff,
  });
  final bool staff;
  final Ticket ticket;
  final List<TicketComment> comments;
  final List<TicketActivity> activity;
  final List<TicketAttachment> attachments;
  final String? pendingResumeStatus;
}

class TicketQuery {
  const TicketQuery({
    this.search = '',
    this.status,
    this.priority,
    this.categoryId,
    this.type,
    this.assigneeId,
    this.view = 'all',
    this.sort = 'updated',
    this.page = 0,
  });
  final String search, view, sort;
  final String? categoryId, assigneeId;
  final TicketStatus? status;
  final TicketPriority? priority;
  final TicketType? type;
  final int page;
}

class TicketPage {
  const TicketPage(this.tickets, this.total);
  final List<Ticket> tickets;
  final int total;
}
