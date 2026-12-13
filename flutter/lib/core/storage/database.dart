import 'dart:io';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../constants/database_constants.dart';
import '../logging/app_logger.dart';
import 'migrations/schema_migrations.dart';
import 'migration_backup.dart';

class AppDatabase {
  AppDatabase(
    this.path, {
    DatabaseFactory? factory,
    this.version = DatabaseConstants.schemaVersion,
    MigrationBackup? backup,
    List<SchemaMigration>? migrations,
  }) : _factory = factory,
       _migrations = migrations ?? foundationMigrations,
       _backup = backup ?? MigrationBackup();
  final MigrationBackup _backup;
  final String path;
  final int version;
  final DatabaseFactory? _factory;
  final List<SchemaMigration> _migrations;
  Database? _connection;
  Future<Database>? _opening;

  Future<Database> open() {
    if (_connection case final db? when db.isOpen) return Future.value(db);
    return _opening ??= _open().whenComplete(() => _opening = null);
  }

  Future<Database> _open() async {
    final DatabaseFactory factory;
    if (_factory != null) {
      factory = _factory;
    } else if (Platform.isWindows) {
      sqfliteFfiInit();
      factory = databaseFactoryFfi;
    } else if (Platform.isAndroid) {
      factory = databaseFactory;
    } else {
      throw UnsupportedError('Unsupported database platform');
    }
    AppLogger.log(LogCategory.db, 'Opening SQLite database');
    Database? opened;
    try {
      opened = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: version,
          onConfigure: (db) async {
            await db.execute('PRAGMA foreign_keys = ON');
            final old = await db.getVersion();
            if (old > 0 && old < version) {
              await _backup.create(db, factory, path, old);
            }
          },
          onCreate: (db, target) => migrate(db, 0, target, _migrations),
          onUpgrade: (db, old, target) => migrate(db, old, target, _migrations),
          onDowngrade: (db, old, target) async {
            throw StateError('Database downgrade is not supported');
          },
        ),
      );
      final result = await opened.rawQuery('PRAGMA quick_check');
      if (result.length != 1 || result.single.values.single != 'ok') {
        throw StateError('SQLite integrity check failed');
      }
      _connection = opened;
      AppLogger.log(
        LogCategory.success,
        'SQLite initialized at schema $version',
      );
      return opened;
    } catch (_) {
      await opened?.close();
      rethrow; // The initializer reports once; never reset or recreate on error.
    }
  }

  Future<void> close() async {
    if (_opening != null) await _opening;
    await _connection?.close();
    _connection = null;
  }

  Future<Database> openDetached(String file, {bool readOnly = true}) async {
    final DatabaseFactory factory;
    if (_factory != null) {
      factory = _factory;
    } else if (Platform.isWindows) {
      sqfliteFfiInit();
      factory = databaseFactoryFfi;
    } else if (Platform.isAndroid) {
      factory = databaseFactory;
    } else {
      throw UnsupportedError('Unsupported database platform');
    }
    return factory.openDatabase(
      file,
      options: OpenDatabaseOptions(readOnly: readOnly, singleInstance: false),
    );
  }
}
