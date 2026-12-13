abstract final class AppConstants {
  static const name = 'TicketFlow';
  static const identifier = 'ticketing_system';
  static const phoneBreakpoint = 600.0;
  static const desktopBreakpoint = 1024.0;
  static const spacing = 24.0;
  static const defaultCategories = [
    'Hardware',
    'Software',
    'Network',
    'Account Access',
    'Product Issue',
    'Billing',
    'General Support',
    'Other',
  ];
}

enum TicketStatus {
  open('open', 'Open'),
  inProgress('in_progress', 'In Progress'),
  pending('pending', 'Pending'),
  resolved('resolved', 'Resolved'),
  closed('closed', 'Closed'),
  cancelled('cancelled', 'Cancelled');

  const TicketStatus(this.code, this.label);
  final String code;
  final String label;
}

enum TicketPriority {
  low('low', 'Low'),
  medium('medium', 'Medium'),
  high('high', 'High'),
  critical('critical', 'Critical');

  const TicketPriority(this.code, this.label);
  final String code;
  final String label;
}
