import 'app_constants.dart';

abstract final class TicketLabels {
  static const newTicket = 'Create Ticket';
  static const myTickets = 'My Tickets';
  static const assigned = 'Assigned To Me';
  static const all = 'Authorized Tickets';
  static const empty = 'No tickets match this view.';
  static const unavailable = 'Ticket unavailable or access denied.';
  static const conflict =
      'This ticket has changed. Refresh before trying again; your changes were not saved.';
  static const failed =
      'The ticket operation could not be completed. Please try again.';
  static const refresh = 'Refresh';
  static const save = 'Save';
  static const cancel = 'Cancel';
  static const internal = 'Internal';
  static const public = 'Public';
  static const reply = 'Add Reply';
  static const note = 'Add Internal Note';
  static const files = 'Attachments';
  static const addFiles = 'Attach Files';
  static const filePolicy =
      'PDF, UTF-8 text, PNG or JPEG. Up to five files, 10 MiB each.';
  static const title = 'Title';
  static const description = 'Description';
  static const category = 'Category';
  static const priority = 'Priority';
  static const status = 'Status';
  static const type = 'Type';
  static const requester = 'Requester';
  static const assignee = 'Assignee';
  static const team = 'Team';
  static const unassigned = 'Unassigned';
  static const activity = 'Activity';
  static const conversation = 'Conversation';
  static const search = 'Search Reference Or Title';
  static const reason = 'Public Reason / Resolution Summary';
  static const awaitingRequester =
      'Awaiting requester (preserve SLA pause history)';
  static const reopen = 'Reopen Ticket';
  static const edit = 'Edit Ticket';
  static const assignment = 'Change Assignment';
  static const transition = 'Change Status';
}

enum TicketType {
  internalIt('internal_it', 'Internal IT'),
  customerSupport('customer_support', 'Customer Support');

  const TicketType(this.code, this.label);
  final String code, label;
  static TicketType parse(String code) =>
      values.firstWhere((value) => value.code == code);
}

abstract final class TicketRules {
  static const maxFileBytes = 10 * 1024 * 1024;
  static const maxFiles = 5;
  static const pageSize = 25;
  static const reopenWindow = Duration(days: 7);
  static const transitions = {
    TicketStatus.open: {
      TicketStatus.inProgress,
      TicketStatus.pending,
      TicketStatus.resolved,
      TicketStatus.cancelled,
    },
    TicketStatus.inProgress: {
      TicketStatus.pending,
      TicketStatus.resolved,
      TicketStatus.cancelled,
    },
    TicketStatus.pending: {
      TicketStatus.open,
      TicketStatus.inProgress,
      TicketStatus.resolved,
      TicketStatus.cancelled,
    },
    TicketStatus.resolved: {TicketStatus.closed, TicketStatus.open},
    TicketStatus.closed: {TicketStatus.open},
    TicketStatus.cancelled: {TicketStatus.open},
  };
  static bool terminal(TicketStatus status) => {
    TicketStatus.resolved,
    TicketStatus.closed,
    TicketStatus.cancelled,
  }.contains(status);
}
