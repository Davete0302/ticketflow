import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';
import '../logging/app_logger.dart';

/// VACUUM INTO creates a consistent live snapshot, including committed WAL data.
/// Unsupported SQLite engines or validation failures abort startup/upgrade.
class MigrationBackup {
  MigrationBackup({this.directory});
  final String? directory;
  Future<String> create(
    Database db,
    DatabaseFactory factory,
    String activePath,
    int version,
  ) async {
    final folder = directory ?? p.join(p.dirname(activePath), 'backups');
    await Directory(folder).create(recursive: true);
    final path = p.join(
      folder,
      'schema-$version-${DateTime.now().toUtc().microsecondsSinceEpoch}-${const Uuid().v4()}.db',
    );
    final pending = '$path.pending';
    AppLogger.log(LogCategory.db, 'Creating pre-upgrade SQLite snapshot');
    await db.execute('VACUUM INTO ?', [pending]);
    // Flush the completed file before validation; no active-WAL file copying.
    final file = await File(pending).open(mode: FileMode.append);
    try {
      await file.flush();
    } finally {
      await file.close();
    }
    final snapshot = await factory.openDatabase(
      pending,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    try {
      final check = await snapshot.rawQuery('PRAGMA integrity_check');
      final foreignKeys = await snapshot.rawQuery('PRAGMA foreign_key_check');
      if (check.length != 1 ||
          check.single.values.single != 'ok' ||
          foreignKeys.isNotEmpty ||
          await snapshot.getVersion() != version) {
        throw StateError('Snapshot validation failed; migration aborted');
      }
    } finally {
      await snapshot.close();
    }
    await File(pending).rename(path);
    AppLogger.log(LogCategory.success, 'Pre-upgrade snapshot verified');
    return path;
  }
}
