import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'password_service.dart';

class StoragePolicy {
  const StoragePolicy({
    this.quotaBytes = 500 * 1024 * 1024,
    this.cleanupHours = 24,
  });
  final int quotaBytes, cleanupHours;
  void validate() {
    if (quotaBytes < 10 * 1024 * 1024 ||
        quotaBytes > 10 * 1024 * 1024 * 1024 ||
        cleanupHours < 24 ||
        cleanupHours > 8760) {
      throw const AccountFailure(
        'Quota must be 10–10240 MiB; cleanup age must be 24–8760 hours.',
      );
    }
  }

  Map<String, Object?> toJson() => {
    'quota_bytes': quotaBytes,
    'cleanup_hours': cleanupHours,
  };
  static Future<StoragePolicy> load(DatabaseExecutor db) async {
    final rows = await db.query(
      'app_metadata',
      where: 'key=?',
      whereArgs: ['attachment_policy'],
    );
    if (rows.isEmpty) return const StoragePolicy();
    final json =
        jsonDecode(rows.single['value'] as String) as Map<String, dynamic>;
    final policy = StoragePolicy(
      quotaBytes: json['quota_bytes'] as int,
      cleanupHours: json['cleanup_hours'] as int,
    );
    policy.validate();
    return policy;
  }
}
