import 'base_model.dart';
import '../constants/auth_constants.dart';

class User extends BaseModel {
  const User({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    this.teamNames = const [],
    required this.username,
    required this.email,
    required this.name,
    required this.roleId,
    required this.role,
    required this.active,
    required this.mustChangePassword,
    required this.lastLoginAt,
  });
  final List<String> teamNames;
  final String username;
  final String? email;
  final String name;
  final String roleId;
  final UserRole role;
  final bool active;
  final bool mustChangePassword;
  final DateTime? lastLoginAt;
  factory User.fromRow(Map<String, Object?> row) => User(
    id: BaseModel.requiredString(row, 'id'),
    teamNames: (row['team_names'] as List?)?.cast<String>() ?? const [],
    username: BaseModel.requiredString(row, 'username'),
    email: _nullableString(row['email']),
    name: BaseModel.requiredString(row, 'name'),
    roleId: BaseModel.requiredString(row, 'role_id'),
    role: UserRole.parse(BaseModel.requiredString(row, 'role_code')),
    active: _boolean(row['active']),
    mustChangePassword: _boolean(row['must_change_password']),
    lastLoginAt: row['last_login_at'] == null
        ? null
        : BaseModel.requiredTimestamp(row, 'last_login_at'),
    createdAt: BaseModel.requiredTimestamp(row, 'created_at'),
    updatedAt: BaseModel.requiredTimestamp(row, 'updated_at'),
  );
  factory User.fromJson(Map<String, Object?> json) => User.fromRow({
    ...json,
    'active': json['active'] is bool
        ? (json['active'] == true ? 1 : 0)
        : throw const FormatException('Invalid active flag'),
    'must_change_password': json['must_change_password'] is bool
        ? (json['must_change_password'] == true ? 1 : 0)
        : throw const FormatException('Invalid password flag'),
  });
  static bool _boolean(Object? value) {
    if (value != 0 && value != 1) {
      throw const FormatException('Invalid boolean');
    }
    return value == 1;
  }

  static String? _nullableString(Object? value) {
    if (value != null && value is! String) {
      throw const FormatException('Invalid nullable string');
    }
    return value as String?;
  }

  @override
  Map<String, Object?> toJson() => {
    ...super.toJson(),
    'username': username,
    'email': email,
    'name': name,
    'role_id': roleId,
    'role_code': role.code,
    'active': active,
    'must_change_password': mustChangePassword,
    'last_login_at': lastLoginAt?.toUtc().toIso8601String(),
  };

  /// Public profile fields only. Credentials are never part of this model.
  Map<String, Object?> toRow() => {
    ...toJson(),
    'active': active ? 1 : 0,
    'must_change_password': mustChangePassword ? 1 : 0,
  }..remove('role_code');
  User copyWith({
    String? name,
    String? username,
    String? email,
    bool clearEmail = false,
    UserRole? role,
    String? roleId,
    bool? active,
    bool? mustChangePassword,
    DateTime? updatedAt,
    DateTime? lastLoginAt,
  }) => User(
    id: id,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    username: username ?? this.username,
    email: clearEmail ? null : email ?? this.email,
    name: name ?? this.name,
    roleId: roleId ?? this.roleId,
    role: role ?? this.role,
    active: active ?? this.active,
    mustChangePassword: mustChangePassword ?? this.mustChangePassword,
    lastLoginAt: lastLoginAt ?? this.lastLoginAt,
  );
}

class Role extends BaseModel {
  const Role({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    required this.code,
    required this.name,
  });
  final UserRole code;
  final String name;
  factory Role.fromRow(Map<String, Object?> row) => Role(
    id: BaseModel.requiredString(row, 'id'),
    createdAt: BaseModel.requiredTimestamp(row, 'created_at'),
    updatedAt: BaseModel.requiredTimestamp(row, 'updated_at'),
    code: UserRole.parse(BaseModel.requiredString(row, 'code')),
    name: BaseModel.requiredString(row, 'name'),
  );
  factory Role.fromJson(Map<String, Object?> json) => Role.fromRow(json);
  @override
  Map<String, Object?> toJson() => {
    ...super.toJson(),
    'code': code.code,
    'name': name,
  };
  Map<String, Object?> toRow() => toJson();
  Role copyWith({String? name, DateTime? updatedAt}) => Role(
    id: id,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    code: code,
    name: name ?? this.name,
  );
}

class Permission extends BaseModel {
  const Permission({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    required this.code,
    required this.description,
  });
  final String code;
  final String description;
  factory Permission.fromRow(Map<String, Object?> row) => Permission(
    id: BaseModel.requiredString(row, 'id'),
    createdAt: BaseModel.requiredTimestamp(row, 'created_at'),
    updatedAt: BaseModel.requiredTimestamp(row, 'updated_at'),
    code: BaseModel.requiredString(row, 'code'),
    description: BaseModel.requiredString(row, 'description'),
  );
  factory Permission.fromJson(Map<String, Object?> json) =>
      Permission.fromRow(json);
  @override
  Map<String, Object?> toJson() => {
    ...super.toJson(),
    'code': code,
    'description': description,
  };
  Map<String, Object?> toRow() => toJson();
  Permission copyWith({String? description, DateTime? updatedAt}) => Permission(
    id: id,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    code: code,
    description: description ?? this.description,
  );
}
