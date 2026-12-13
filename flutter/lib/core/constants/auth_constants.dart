enum UserRole {
  administrator('administrator', 'Administrator'),
  supportAgent('support_agent', 'Support Agent'),
  employee('employee', 'Employee'),
  customer('customer', 'Customer');

  const UserRole(this.code, this.label);
  final String code;
  final String label;
  static UserRole parse(String code) => values.firstWhere(
    (value) => value.code == code,
    orElse: () => throw const FormatException('Unknown role'),
  );
}

abstract final class Permissions {
  static const manageUsers = 'users.manage';
  static const manageRoles = 'roles.assign';
  static const manageSettings = 'settings.manage';
  static const viewAllTickets = 'tickets.view_all';
  static const viewSupportTickets = 'tickets.view_authorized';
  static const assignTickets = 'tickets.assign';
  static const respondTickets = 'tickets.respond';
  static const updateTickets = 'tickets.update_status';
  static const resolveTickets = 'tickets.resolve';
  static const createInternal = 'tickets.create_internal';
  static const createCustomer = 'tickets.create_customer';
  static const viewOwn = 'tickets.view_own';
  static const replyOwn = 'tickets.reply_own';
  static const editProfile = 'profile.edit';
  static const createOnBehalf = 'tickets.create_on_behalf';
  static const editTickets = 'tickets.edit';
  static const changePriority = 'tickets.change_priority';
  static const changeCategory = 'tickets.change_category';
  static const internalNotes = 'tickets.internal_notes';
  static const definitions = {
    createOnBehalf: 'Create tickets on behalf of active users',
    editTickets: 'Edit authorized ticket details',
    changePriority: 'Change authorized ticket priorities',
    changeCategory: 'Change authorized ticket categories',
    internalNotes: 'Add internal notes to authorized tickets',
    manageUsers: 'Manage local user accounts',
    manageRoles: 'Assign fixed roles',
    manageSettings: 'Manage categories, teams, backups and storage settings',
    viewAllTickets: 'View all tickets when implemented',
    viewSupportTickets: 'View authorized support tickets when implemented',
    assignTickets: 'Assign authorized tickets when implemented',
    respondTickets: 'Respond to authorized tickets when implemented',
    updateTickets: 'Update authorized ticket statuses when implemented',
    resolveTickets: 'Resolve authorized tickets when implemented',
    createInternal: 'Create internal IT tickets when implemented',
    createCustomer: 'Create customer support tickets when implemented',
    viewOwn: 'View own tickets when implemented',
    replyOwn: 'Reply to own tickets when implemented',
    editProfile: 'Edit own profile',
  };
  static Set<String> forRole(UserRole role) => switch (role) {
    UserRole.administrator => definitions.keys.toSet(),
    UserRole.supportAgent => {
      createOnBehalf,
      editTickets,
      changePriority,
      changeCategory,
      internalNotes,
      viewSupportTickets,
      assignTickets,
      respondTickets,
      updateTickets,
      resolveTickets,
      createInternal,
      viewOwn,
      replyOwn,
      editProfile,
    },
    UserRole.employee => {createInternal, viewOwn, replyOwn, editProfile},
    UserRole.customer => {createCustomer, viewOwn, replyOwn, editProfile},
  };
}

abstract final class AuthConstants {
  static const bcryptRounds = 12;
  static const minPasswordLength = 12;
  static const maxPasswordBytes = 72;
  static const idleTimeout = Duration(minutes: 15);
  static const loginFailures = 5;
  static const loginCooldown = Duration(seconds: 30);
  static const refreshInterval = Duration(seconds: 30);
}
