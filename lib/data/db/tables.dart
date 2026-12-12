import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../../core/ids.dart';

/// Columns every syncable table carries (UUID id, audit timestamps,
/// soft delete, device id). Dates are ISO-8601 TEXT.
mixin SyncColumns on Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get createdAt => text().clientDefault(nowUtcIso)();
  TextColumn get updatedAt => text().clientDefault(nowUtcIso)();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get deviceId => text().clientDefault(() => DeviceIdHolder.value)();
}

/// Dropdown lists (hidden "Lists" sheet).
@DataClassName('Lookup')
class Lookups extends Table with SyncColumns {
  /// contact_type / outcome / status / category / source
  TextColumn get type => text()();

  /// Stable key, e.g. ORDER_CONFIRMED, CLOSED.
  TextColumn get code => text()();
  TextColumn get labelEn => text()();
  TextColumn get labelAr => text()();
  IntColumn get sort => integer().withDefault(const Constant(0))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();

  /// Logic depends on it; cannot be deleted.
  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
        {type, code},
      ];
}

@DataClassName('Customer')
@TableIndex(name: 'idx_customers_phone', columns: {#phone})
@TableIndex(name: 'idx_customers_name', columns: {#name})
class Customers extends Table with SyncColumns {
  TextColumn get code => text().unique()();
  TextColumn get name => text()();

  /// Normalised E.164 (+249XXXXXXXXX).
  TextColumn get phone => text().nullable()();

  /// As typed (audit).
  TextColumn get phoneRaw => text().nullable()();
  TextColumn get company => text().nullable()();
  TextColumn get city => text().nullable()();
  TextColumn get categoryId => text().nullable().references(Lookups, #id)();
  TextColumn get sourceId => text().nullable().references(Lookups, #id)();
  TextColumn get dateAdded => text().nullable()();
  TextColumn get accountManager => text().nullable()();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Follow-Up Log.
@DataClassName('Interaction')
@TableIndex(
    name: 'idx_interactions_customer_date', columns: {#customerId, #occurredOn})
@TableIndex(name: 'idx_interactions_date', columns: {#occurredOn})
@TableIndex(
    name: 'idx_interactions_followup_status',
    columns: {#nextFollowUp, #statusId})
class Interactions extends Table with SyncColumns {
  IntColumn get logNo => integer().unique()();
  TextColumn get customerId => text().references(Customers, #id)();
  TextColumn get occurredOn => text()();
  TextColumn get occurredTime => text().nullable()();
  TextColumn get contactTypeId => text().nullable().references(Lookups, #id)();
  TextColumn get subject => text().nullable()();
  TextColumn get conversation => text().nullable()();
  TextColumn get outcomeId => text().nullable().references(Lookups, #id)();
  TextColumn get statusId => text().references(Lookups, #id)();
  TextColumn get nextAction => text().nullable()();
  TextColumn get nextFollowUp => text().nullable()();
  TextColumn get reminderAt => text().nullable()();
  TextColumn get handledBy => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('Attachment')
class Attachments extends Table with SyncColumns {
  TextColumn get interactionId => text().references(Interactions, #id)();

  /// voice_note / photo / link
  TextColumn get kind => text()();
  TextColumn get pathOrUrl => text()();
  IntColumn get durationMs => integer().nullable()();
  TextColumn get transcript => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('Holiday')
class Holidays extends Table with SyncColumns {
  TextColumn get date => text().unique()();
  TextColumn get name => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Staff list for "Handled by" (decision #6, pick-from-list mode).
@DataClassName('StaffMember')
class Staff extends Table with SyncColumns {
  @override
  String get tableName => 'staff';

  TextColumn get name => text()();
  BoolColumn get active => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Key/value settings.
@DataClassName('SettingRow')
class AppSettings extends Table {
  @override
  String get tableName => 'settings';

  TextColumn get settingKey => text().named('key')();
  TextColumn get settingValue => text().named('value')();
  TextColumn get updatedAt => text().clientDefault(nowUtcIso)();
  TextColumn get deviceId => text().clientDefault(() => DeviceIdHolder.value)();

  @override
  Set<Column<Object>> get primaryKey => {settingKey};
}
