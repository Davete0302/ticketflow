import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ticketing_system/core/storage/database.dart';
import 'package:ticketing_system/core/storage/migrations/schema_migrations.dart';

void main() {
  sqfliteFfiInit();
  late Directory temporary;
  late String path;
  final connections = <AppDatabase>[];
  AppDatabase database({int version = 1, List<SchemaMigration>? migrations}) {
    final store = AppDatabase(
      path,
      factory: databaseFactoryFfi,
      version: version,
      migrations: migrations,
    );
    connections.add(store);
    return store;
  }

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('ticketflow-db-test-');
    path = p.join(temporary.path, 'disposable.db');
  });
  tearDown(() async {
    for (final connection in connections) {
      await connection.close();
    }
    connections.clear();
    await temporary.delete(recursive: true);
  });
  test('initializes once, enforces FKs, retains metadata on reopen', () async {
    final store = database();
    final opened = await Future.wait([store.open(), store.open()]);
    expect(identical(opened[0], opened[1]), isTrue);
    final db = opened.first;
    expect(await db.getVersion(), 1);
    expect((await db.rawQuery('PRAGMA foreign_keys')).single.values.single, 1);
    expect(
      (await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name != 'android_metadata'",
      )).map((row) => row['name']),
      ['app_metadata'],
    );
    final before = await db.query('app_metadata');
    await store.close();
    final reopened = await store.open();
    expect(await reopened.query('app_metadata'), before);
    await reopened.execute('CREATE TABLE test_parent (id INTEGER PRIMARY KEY)');
    await reopened.execute(
      'CREATE TABLE test_child (parent_id INTEGER REFERENCES test_parent(id))',
    );
    await expectLater(
      reopened.insert('test_child', {'parent_id': 99}),
      throwsA(isA<DatabaseException>()),
    );
  });
  test('upgrades incrementally and preserves version 1 data', () async {
    final first = database();
    final original = await (await first.open()).query('app_metadata');
    await first.close();
    final next = database(
      version: 2,
      migrations: [
        ...foundationMigrations.where((step) => step.version == 1),
        SchemaMigration(
          2,
          (db) =>
              db.execute('CREATE TABLE test_upgrade (id INTEGER PRIMARY KEY)'),
        ),
      ],
    );
    final upgraded = await next.open();
    expect(await upgraded.getVersion(), 2);
    expect(await upgraded.query('app_metadata'), original);
    await next.close();
    expect(await (await next.open()).getVersion(), 2);
  });
  test(
    'failed migration rolls back schema and user_version; no reset',
    () async {
      final first = database();
      final original = await (await first.open()).query('app_metadata');
      await first.close();
      final broken = database(
        version: 2,
        migrations: [
          ...foundationMigrations.where((step) => step.version == 1),
          SchemaMigration(2, (db) async {
            await db.execute('CREATE TABLE rolled_back (id INTEGER)');
            throw StateError('simulated migration failure');
          }),
        ],
      );
      await expectLater(broken.open(), throwsStateError);
      final db = await database().open();
      expect(await db.getVersion(), 1);
      expect(await db.query('app_metadata'), original);
      expect(
        await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE name = 'rolled_back'",
        ),
        isEmpty,
      );
    },
  );
  test('corruption fails without replacing the file', () async {
    final bytes = List.generate(256, (i) => i % 255);
    await File(path).writeAsBytes(bytes);
    await expectLater(database().open(), throwsA(anything));
    expect(await File(path).readAsBytes(), bytes);
  });
}
