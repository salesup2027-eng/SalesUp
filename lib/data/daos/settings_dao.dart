import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../../core/ids.dart';
import '../db/database.dart';

class SettingsDao {
  SettingsDao(this.db);
  final AppDatabase db;

  Map<String, String> _toMap(List<SettingRow> rows) =>
      {for (final r in rows) r.settingKey: r.settingValue};

  Stream<Map<String, String>> watchAll() =>
      db.select(db.appSettings).watch().map(_toMap);

  Future<Map<String, String>> getAll() async =>
      _toMap(await db.select(db.appSettings).get());

  Future<void> put(String key, String value) =>
      db.into(db.appSettings).insertOnConflictUpdate(AppSettingsCompanion.insert(
            settingKey: key,
            settingValue: value,
            updatedAt: Value(nowUtcIso()),
            deviceId: Value(DeviceIdHolder.value),
          ));
}
