import 'package:sqflite/sqflite.dart';
import 'account_migration.dart';
import 'ticket_migration.dart';

class SchemaMigration {
  const SchemaMigration(this.version, this.apply);
  final int version;
  final Future<void> Function(Database db) apply;
}

final foundationMigrations = <SchemaMigration>[
  SchemaMigration(1, (db) async {
    await db.execute('''CREATE TABLE app_metadata (
      key TEXT PRIMARY KEY NOT NULL,
      value TEXT NOT NULL,
      created_at TEXT NOT NULL
    )''');
    await db.insert('app_metadata', {
      'key': 'initialized_at',
      'value': DateTime.now().toUtc().toIso8601String(),
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }),
  SchemaMigration(2, createAccounts),
  SchemaMigration(3, createTicketSchema),
];

Future<void> migrate(
  Database db,
  int from,
  int to,
  List<SchemaMigration> migrations,
) async {
  // sqflite wraps onCreate/onUpgrade + user_version in one transaction.
  for (var version = from + 1; version <= to; version++) {
    final steps = migrations.where((step) => step.version == version).toList();
    if (steps.length != 1) {
      throw StateError('Expected one migration for version $version');
    }
    await steps.single.apply(db);
  }
}
