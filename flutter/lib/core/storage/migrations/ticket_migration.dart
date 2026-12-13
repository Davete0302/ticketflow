import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../../constants/auth_constants.dart';

Future<void> createTicketSchema(Database db) async {
  await db.execute(
    '''CREATE TABLE teams(id TEXT PRIMARY KEY NOT NULL,name TEXT NOT NULL UNIQUE,active INTEGER NOT NULL CHECK(active IN(0,1)),created_at TEXT NOT NULL,updated_at TEXT NOT NULL)''',
  );
  await db.execute(
    '''CREATE TABLE team_members(team_id TEXT NOT NULL REFERENCES teams(id),user_id TEXT NOT NULL REFERENCES users(id),PRIMARY KEY(team_id,user_id))''',
  );
  await db.execute(
    'CREATE INDEX team_members_user_idx ON team_members(user_id)',
  );
  await db.execute(
    '''CREATE TABLE categories(id TEXT PRIMARY KEY NOT NULL,name TEXT NOT NULL,ticket_type TEXT NOT NULL CHECK(ticket_type IN('internal_it','customer_support','both')),default_team_id TEXT REFERENCES teams(id),active INTEGER NOT NULL CHECK(active IN(0,1)),created_at TEXT NOT NULL,updated_at TEXT NOT NULL,UNIQUE(name,ticket_type))''',
  );
  await db.execute(
    'CREATE TABLE ticket_sequences(scope TEXT PRIMARY KEY NOT NULL,next_value INTEGER NOT NULL CHECK(next_value>0))',
  );
  await db.insert('ticket_sequences', {'scope': 'local', 'next_value': 1});
  await db.execute(
    '''CREATE TABLE tickets(id TEXT PRIMARY KEY NOT NULL,reference TEXT NOT NULL UNIQUE,
    title TEXT NOT NULL CHECK(length(trim(title)) BETWEEN 1 AND 200),description TEXT NOT NULL CHECK(length(trim(description)) BETWEEN 1 AND 20000),
    type TEXT NOT NULL CHECK(type IN('internal_it','customer_support')),category_id TEXT NOT NULL REFERENCES categories(id),
    priority TEXT NOT NULL CHECK(priority IN('low','medium','high','critical')),requester_id TEXT NOT NULL REFERENCES users(id),creator_id TEXT NOT NULL REFERENCES users(id),
    assignee_id TEXT REFERENCES users(id),team_id TEXT REFERENCES teams(id),status TEXT NOT NULL CHECK(status IN('open','in_progress','pending','resolved','closed','cancelled')),
    version INTEGER NOT NULL DEFAULT 1 CHECK(version>0),resolved_at TEXT,closed_at TEXT,cancelled_at TEXT,reopened_at TEXT,created_at TEXT NOT NULL,updated_at TEXT NOT NULL)''',
  );
  await db.execute(
    '''CREATE TABLE comments(id TEXT PRIMARY KEY NOT NULL,ticket_id TEXT NOT NULL REFERENCES tickets(id),author_id TEXT NOT NULL REFERENCES users(id),body TEXT NOT NULL CHECK(length(trim(body)) BETWEEN 1 AND 20000),visibility TEXT NOT NULL CHECK(visibility IN('public','internal')),created_at TEXT NOT NULL,updated_at TEXT NOT NULL)''',
  );
  await db.execute(
    '''CREATE TABLE attachments(id TEXT PRIMARY KEY NOT NULL,ticket_id TEXT NOT NULL REFERENCES tickets(id),comment_id TEXT REFERENCES comments(id),uploader_id TEXT NOT NULL REFERENCES users(id),original_name TEXT NOT NULL,storage_key TEXT NOT NULL UNIQUE,mime_type TEXT NOT NULL,byte_size INTEGER NOT NULL CHECK(byte_size BETWEEN 1 AND 10485760),sha256 TEXT NOT NULL,visibility TEXT NOT NULL CHECK(visibility IN('public','internal')),state TEXT NOT NULL CHECK(state IN('staged','ready','failed')),created_at TEXT NOT NULL,updated_at TEXT NOT NULL)''',
  );
  await db.execute(
    '''CREATE TABLE ticket_activity(id TEXT PRIMARY KEY NOT NULL,ticket_id TEXT NOT NULL REFERENCES tickets(id),actor_id TEXT REFERENCES users(id),actor_kind TEXT NOT NULL CHECK(actor_kind IN('user','system','automation')),action TEXT NOT NULL,occurred_at TEXT NOT NULL,old_values_json TEXT,new_values_json TEXT,description TEXT NOT NULL,visibility TEXT NOT NULL CHECK(visibility IN('public','internal')),request_id TEXT)''',
  );
  await db.execute(
    "CREATE TRIGGER ticket_activity_no_update BEFORE UPDATE ON ticket_activity BEGIN SELECT RAISE(ABORT,'Activity is append-only'); END",
  );
  await db.execute(
    "CREATE TRIGGER ticket_activity_no_delete BEFORE DELETE ON ticket_activity BEGIN SELECT RAISE(ABORT,'Activity is append-only'); END",
  );
  // Timestamp history only. Targets, deadlines, calendars/escalations are Phase 8.
  await db.execute(
    '''CREATE TABLE ticket_sla(ticket_id TEXT PRIMARY KEY NOT NULL REFERENCES tickets(id),created_at TEXT NOT NULL,first_response_at TEXT,cycle INTEGER NOT NULL CHECK(cycle>0),cycle_started_at TEXT NOT NULL,resolved_at TEXT,pending_started_at TEXT,pending_resume_status TEXT,pending_reason TEXT)''',
  );
  await db.execute(
    '''CREATE TABLE sla_cycles(id TEXT PRIMARY KEY NOT NULL,ticket_id TEXT NOT NULL REFERENCES tickets(id),cycle INTEGER NOT NULL,started_at TEXT NOT NULL,first_response_at TEXT,resolved_at TEXT,ended_at TEXT,end_status TEXT,UNIQUE(ticket_id,cycle))''',
  );
  await db.execute(
    '''CREATE TABLE sla_pauses(id TEXT PRIMARY KEY NOT NULL,ticket_id TEXT NOT NULL REFERENCES tickets(id),cycle INTEGER NOT NULL,started_at TEXT NOT NULL,ended_at TEXT,reason TEXT NOT NULL)''',
  );
  await db.execute(
    'CREATE UNIQUE INDEX sla_one_pause_idx ON sla_pauses(ticket_id) WHERE ended_at IS NULL',
  );
  for (final spec in [
    'tickets(requester_id,created_at,id)',
    'tickets(assignee_id,status,updated_at,id)',
    'tickets(team_id,status,updated_at,id)',
    'tickets(status,priority,created_at,id)',
    'tickets(category_id,created_at,id)',
    'tickets(type,status,created_at,id)',
    'tickets(creator_id)',
    'categories(default_team_id)',
    'comments(ticket_id,created_at,id)',
    'comments(author_id)',
    'attachments(ticket_id,state,created_at,id)',
    'attachments(comment_id)',
    'attachments(uploader_id)',
    'ticket_activity(ticket_id,occurred_at,id)',
    'ticket_activity(actor_id)',
    'sla_pauses(ticket_id,cycle,started_at)',
  ].indexed) {
    await db.execute('CREATE INDEX ticket_index_${spec.$1} ON ${spec.$2}');
  }
  final now = DateTime.now().toUtc().toIso8601String(),
      team = const Uuid().v4();
  await db.insert('teams', {
    'id': team,
    'name': 'Technical Support',
    'active': 1,
    'created_at': now,
    'updated_at': now,
  });
  await db.rawInsert(
    '''INSERT INTO team_members(team_id,user_id) SELECT ?,u.id FROM users u JOIN roles r ON r.id=u.role_id WHERE u.active=1 AND r.code IN('administrator','support_agent')''',
    [team],
  );
  for (final category in {
    'Hardware': 'internal_it',
    'Software': 'internal_it',
    'Network': 'internal_it',
    'Account Access': 'internal_it',
    'Product Issue': 'customer_support',
    'Billing': 'customer_support',
    'General Support': 'both',
    'Other': 'both',
  }.entries) {
    await db.insert('categories', {
      'id': const Uuid().v4(),
      'name': category.key,
      'ticket_type': category.value,
      'default_team_id': team,
      'active': 1,
      'created_at': now,
      'updated_at': now,
    });
  }
  // Add Phase 3 grants only; never restore a previously revoked Phase 2 grant.
  final newCodes = {
    Permissions.createOnBehalf,
    Permissions.editTickets,
    Permissions.changePriority,
    Permissions.changeCategory,
    Permissions.internalNotes,
  };
  for (final code in newCodes) {
    final id = const Uuid().v4();
    await db.insert('permissions', {
      'id': id,
      'code': code,
      'description': Permissions.definitions[code],
      'created_at': now,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await db.rawInsert(
      "INSERT OR IGNORE INTO role_permissions(role_id,permission_id) SELECT r.id,p.id FROM roles r JOIN permissions p ON p.code=? WHERE r.code IN('administrator','support_agent')",
      [code],
    );
  }
}
