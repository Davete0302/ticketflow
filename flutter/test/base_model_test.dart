import 'package:flutter_test/flutter_test.dart';
import 'package:ticketing_system/core/models/base_model.dart';

class ExampleModel extends BaseModel {
  const ExampleModel({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
  });
  factory ExampleModel.fromJson(Map<String, Object?> map) => ExampleModel(
    id: BaseModel.requiredString(map, 'id'),
    createdAt: BaseModel.requiredTimestamp(map, 'created_at'),
    updatedAt: BaseModel.requiredTimestamp(map, 'updated_at'),
  );
}

void main() {
  test('rejects calendar rollover rather than silently changing the date', () {
    expect(
      () =>
          BaseModel.requiredTimestamp({'date': '2026-02-30T06:00:00Z'}, 'date'),
      throwsFormatException,
    );
    expect(
      () =>
          BaseModel.requiredTimestamp({'date': '2026-11-06T25:00:00Z'}, 'date'),
      throwsFormatException,
    );
  });
  test('serializes consistently and normalizes timezone offsets to UTC', () {
    final model = ExampleModel.fromJson({
      'id': 'example',
      'created_at': '2026-11-06T14:00:00+08:00',
      'updated_at': '2026-11-06T06:00:00Z',
    });
    expect(model.createdAt, DateTime.utc(2026, 11, 6, 6));
    expect(model.toJson(), {
      'id': 'example',
      'created_at': '2026-11-06T06:00:00.000Z',
      'updated_at': '2026-11-06T06:00:00.000Z',
    });
    expect(ExampleModel.fromJson(model.toJson()).toJson(), model.toJson());
  });
  test('rejects absent/wrong identifiers and timestamps without timezone', () {
    expect(
      () => BaseModel.requiredString({'id': null}, 'id'),
      throwsFormatException,
    );
    expect(
      () => BaseModel.requiredString({'id': 42}, 'id'),
      throwsFormatException,
    );
    expect(
      () =>
          BaseModel.requiredTimestamp({'date': '2026-11-06T14:00:00'}, 'date'),
      throwsFormatException,
    );
    expect(
      () => BaseModel.requiredTimestamp({'date': 'garbageZ'}, 'date'),
      throwsFormatException,
    );
  });
}
