import 'dart:io';
import 'package:path/path.dart' as p;
import '../logging/app_logger.dart';
import 'administration_service.dart';
import 'attachment_service.dart';
import 'storage_policy.dart';

class MaintenanceResult {
  const MaintenanceResult(this.failed, this.deleted, this.readyMissing);
  final int failed, deleted, readyMissing;
}

class AttachmentMaintenanceService {
  AttachmentMaintenanceService(
    this.admin,
    this.files, {
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());
  final AdministrationService admin;
  final AttachmentService files;
  final DateTime Function() _clock;
  Future<MaintenanceResult> run() => files.coordinator.maintenance(
    () => admin.tickets.auth.administratorMaintenance((db, actor) async {
      final result = await db.transaction((txn) async {
        final policy = await StoragePolicy.load(txn),
            cutoff = _clock().subtract(Duration(hours: policy.cleanupHours));
        final failed = await txn.update(
          'attachments',
          {'state': 'failed', 'updated_at': _clock().toUtc().toIso8601String()},
          where: 'state=? AND updated_at<?',
          whereArgs: ['staged', cutoff.toUtc().toIso8601String()],
        );
        final ready = await txn.query(
          'attachments',
          columns: ['id', 'storage_key'],
          where: 'state=?',
          whereArgs: ['ready'],
        );
        var missing = 0, deleted = 0;
        for (final row in ready) {
          final key = row['storage_key'] as String;
          if (!RegExp(r'^[0-9a-f-]{36}\.(pdf|txt|png|jpg|jpeg)$').hasMatch(key))
            continue;
          if (await FileSystemEntity.type(
                p.join(files.root, key),
                followLinks: false,
              ) !=
              FileSystemEntityType.file) {
            await txn.update(
              'attachments',
              {
                'state': 'failed',
                'updated_at': _clock().toUtc().toIso8601String(),
              },
              where: 'id=? AND state=?',
              whereArgs: [row['id'], 'ready'],
            );
            missing++;
          }
        }
        for (final directory in [files.root, p.join(files.root, '.staging')]) {
          if (!await Directory(directory).exists()) continue;
          await for (final item in Directory(
            directory,
          ).list(followLinks: false)) {
            if (item is! File) continue;
            final name = p.basename(item.path);
            final managed = directory == files.root
                ? RegExp(
                    r'^[0-9a-f-]{36}\.(pdf|txt|png|jpg|jpeg)$',
                  ).hasMatch(name)
                : RegExp(r'^[0-9a-f-]{36}\.part$').hasMatch(name);
            if (!managed ||
                (await item.stat()).modified.toUtc().isAfter(cutoff))
              continue;
            // Check the live reference while the transaction prevents publication.
            if ((await txn.query(
              'attachments',
              columns: ['id'],
              where: 'storage_key=? AND state=?',
              whereArgs: [name, 'ready'],
              limit: 1,
            )).isNotEmpty)
              continue;
            await item.delete();
            deleted++;
          }
        }
        await admin.audit(txn, actor, 'attachment_maintenance', {
          'abandoned_failed': failed,
          'files_deleted': deleted,
          'ready_missing': missing,
        });
        return MaintenanceResult(failed, deleted, missing);
      });
      admin.tickets.changed();
      AppLogger.log(
        LogCategory.info,
        'Attachment maintenance: ${result.failed} abandoned, ${result.deleted} removed, ${result.readyMissing} missing',
      );
      return result;
    }),
  );
}
