/// Minimal domain contract; SQL and mode selection belong elsewhere.
abstract class BaseModel {
  const BaseModel({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
  });
  final String id;
  final DateTime createdAt;
  final DateTime updatedAt;
  Map<String, Object?> toJson() => {
    'id': id,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
  };
  static String requiredString(Map<String, Object?> map, String key) {
    final value = map[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Expected non-empty $key');
    }
    return value;
  }

  static DateTime requiredTimestamp(Map<String, Object?> map, String key) {
    final value = requiredString(map, key);
    final parts = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$',
    ).firstMatch(value);
    if (parts == null) {
      throw FormatException('Expected RFC3339 timestamp for $key');
    }
    final fields = [for (var i = 1; i <= 6; i++) int.parse(parts.group(i)!)];
    final normalized = DateTime.utc(
      fields[0],
      fields[1],
      fields[2],
      fields[3],
      fields[4],
      fields[5],
    );
    if (normalized.year != fields[0] ||
        normalized.month != fields[1] ||
        normalized.day != fields[2] ||
        normalized.hour != fields[3] ||
        normalized.minute != fields[4] ||
        normalized.second != fields[5]) {
      throw FormatException('Invalid calendar timestamp for $key');
    }
    final zone = parts.group(7)!;
    if (zone != 'Z' &&
        (int.parse(zone.substring(1, 3)) > 23 ||
            int.parse(zone.substring(4, 6)) > 59)) {
      throw FormatException('Invalid timezone for $key');
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) throw FormatException('Invalid timestamp for $key');
    return parsed.toUtc();
  }
}
