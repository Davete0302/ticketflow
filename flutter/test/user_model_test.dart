import 'package:flutter_test/flutter_test.dart';
import 'package:ticketing_system/core/constants/auth_constants.dart';
import 'package:ticketing_system/core/models/user.dart';

void main() {
  final stamp = DateTime.utc(2026, 11, 6);
  final user = User(
    id: '2d6799bc-bba9-48b7-a486-822a3bbdb0c1',
    createdAt: stamp,
    updatedAt: stamp,
    username: 'example',
    email: null,
    name: 'Example',
    roleId: '21ee75ac-79df-4606-9aaa-d32942d81fa1',
    role: UserRole.employee,
    active: true,
    mustChangePassword: false,
    lastLoginAt: null,
  );
  test('public user JSON/row roundtrip excludes credential material', () {
    expect(User.fromJson(user.toJson()).toJson(), user.toJson());
    expect(
      User.fromRow({...user.toRow(), 'role_code': user.role.code}).toJson(),
      user.toJson(),
    );
    expect(user.toJson().keys, isNot(contains('password_hash')));
    expect(user.toRow().keys, isNot(contains('password_hash')));
    expect(
      user
          .copyWith(email: 'test@example.test')
          .copyWith(clearEmail: true)
          .email,
      isNull,
    );
  });
  test('user parsing rejects malformed required fields and flags', () {
    expect(
      () => User.fromJson({...user.toJson(), 'active': 1}),
      throwsFormatException,
    );
    expect(
      () => User.fromJson({...user.toJson(), 'role_code': 'root'}),
      throwsFormatException,
    );
    expect(
      () => User.fromJson({...user.toJson(), 'created_at': null}),
      throwsFormatException,
    );
    expect(
      () => User.fromJson({...user.toJson(), 'username': ''}),
      throwsFormatException,
    );
  });
  test('role and permission models roundtrip stable codes and timestamps', () {
    final role = Role(
      id: user.roleId,
      createdAt: stamp,
      updatedAt: stamp,
      code: UserRole.employee,
      name: 'Employee',
    );
    expect(Role.fromRow(role.toRow()).toJson(), role.toJson());
    final permission = Permission(
      id: user.id,
      createdAt: stamp,
      updatedAt: stamp,
      code: Permissions.editProfile,
      description: 'Edit profile',
    );
    expect(
      Permission.fromJson(permission.toJson()).toRow(),
      permission.toRow(),
    );
    expect(permission.copyWith(description: 'Updated').description, 'Updated');
  });
}
