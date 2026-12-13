import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../../constants/auth_constants.dart';

Future<void> createAccounts(Database db) async {
  await db.execute('''CREATE TABLE roles (
    id TEXT PRIMARY KEY NOT NULL, code TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
    CHECK(code IN ('administrator','support_agent','employee','customer')))''');
  await db.execute(
    '''CREATE TABLE permissions (
    id TEXT PRIMARY KEY NOT NULL, code TEXT NOT NULL UNIQUE,
    description TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL)''',
  );
  await db.execute('''CREATE TABLE role_permissions (
    role_id TEXT NOT NULL REFERENCES roles(id), permission_id TEXT NOT NULL REFERENCES permissions(id),
    PRIMARY KEY(role_id,permission_id))''');
  await db.execute(
    'CREATE INDEX role_permissions_permission_idx ON role_permissions(permission_id)',
  );
  await db.execute('''CREATE TABLE users (
    id TEXT PRIMARY KEY NOT NULL,
    username TEXT NOT NULL UNIQUE CHECK(username = lower(trim(username))),
    email TEXT UNIQUE CHECK(email IS NULL OR (email = lower(trim(email)) AND length(email) > 0)),
    name TEXT NOT NULL CHECK(length(trim(name)) BETWEEN 1 AND 100),
    password_hash TEXT NOT NULL, role_id TEXT NOT NULL REFERENCES roles(id),
    active INTEGER NOT NULL CHECK(active IN (0,1)), must_change_password INTEGER NOT NULL CHECK(must_change_password IN (0,1)),
    last_login_at TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL)''');
  await db.execute(
    'CREATE INDEX users_role_active_idx ON users(role_id,active)',
  );
  await db.execute('CREATE INDEX users_name_idx ON users(name)');
  await db.execute('''CREATE TABLE security_audit (
    id TEXT PRIMARY KEY NOT NULL, action TEXT NOT NULL,
    actor_id TEXT REFERENCES users(id), target_user_id TEXT NOT NULL REFERENCES users(id),
    occurred_at TEXT NOT NULL, metadata_json TEXT NOT NULL)''');
  await db.execute(
    'CREATE INDEX security_audit_target_idx ON security_audit(target_user_id,occurred_at)',
  );
  await db.execute(
    'CREATE INDEX security_audit_actor_idx ON security_audit(actor_id,occurred_at)',
  );
  await db.execute(
    "CREATE TRIGGER security_audit_no_update BEFORE UPDATE ON security_audit BEGIN SELECT RAISE(ABORT,'Audit history is append-only'); END",
  );
  await db.execute(
    "CREATE TRIGGER security_audit_no_delete BEFORE DELETE ON security_audit BEGIN SELECT RAISE(ABORT,'Audit history is append-only'); END",
  );
  await seedAccountPermissions(db);
}

Future<void> seedAccountPermissions(DatabaseExecutor db) async {
  final now = DateTime.now().toUtc().toIso8601String();
  for (final entry in Permissions.definitions.entries) {
    await db.insert('permissions', {
      'id': const Uuid().v4(),
      'code': entry.key,
      'description': entry.value,
      'created_at': now,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }
  for (final role in UserRole.values) {
    await db.insert('roles', {
      'id': const Uuid().v4(),
      'code': role.code,
      'name': role.label,
      'created_at': now,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    final id = (await db.query(
      'roles',
      columns: ['id'],
      where: 'code = ?',
      whereArgs: [role.code],
    )).single['id'];
    for (final code in Permissions.forRole(role)) {
      final permission = (await db.query(
        'permissions',
        columns: ['id'],
        where: 'code = ?',
        whereArgs: [code],
      )).single['id'];
      await db.insert('role_permissions', {
        'role_id': id,
        'permission_id': permission,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }
}
