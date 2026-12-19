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

  // ---- 0.5.0 (schema 2): registration data and classification ----

  /// Name in the other language (Arabic ⇄ English).
  TextColumn get nameAlt => text().nullable()();
  TextColumn get contactPerson => text().nullable()();
  TextColumn get jobTitle => text().nullable()();

  /// Second phone, normalised (+249…) and as typed.
  TextColumn get phone2 => text().nullable()();
  TextColumn get phone2Raw => text().nullable()();

  /// WhatsApp number, normalised and as typed (blank = use [phone]).
  TextColumn get whatsapp => text().nullable()();
  TextColumn get whatsappRaw => text().nullable()();
  TextColumn get email => text().nullable()();

  /// Sudanese state (e.g. Red Sea), then [city], then street address.
  TextColumn get state => text().nullable()();
  TextColumn get address => text().nullable()();
  TextColumn get commercialRegNo => text().nullable()();
  TextColumn get taxNo => text().nullable()();

  /// Class A / B / C (lookup type customer_class).
  TextColumn get classId => text().nullable().references(Lookups, #id)();

  /// Individual / Company / Government / Dealer (lookup customer_type).
  TextColumn get typeId => text().nullable().references(Lookups, #id)();

  /// Prospect / Closing deal / Regular customer / Inactive / Lost
  /// (lookup customer_status; codes LEAD / CLOSING / ACTIVE / …).
  TextColumn get statusId => text().nullable().references(Lookups, #id)();

  /// Product interest: comma-separated `category` lookup ids. The first one
  /// is also stored in [categoryId] (Excel Customers F).
  TextColumn get productIds => text().nullable()();
  RealColumn get creditLimit => real().nullable()();
  TextColumn get creditCurrency => text().nullable()();
  TextColumn get paymentTerms => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Product catalog (0.6.0, schema 3): gensets, solar, tractors, spare
/// parts … Prices are list prices; stock is optional.
@DataClassName('Product')
@TableIndex(name: 'idx_products_name', columns: {#name})
@TableIndex(name: 'idx_products_category', columns: {#categoryId})
class Products extends Table with SyncColumns {
  /// Readable code, P-0001 …
  TextColumn get code => text().unique()();
  TextColumn get name => text()();

  /// Name in the other language (Arabic ⇄ English).
  TextColumn get nameAlt => text().nullable()();

  /// Product category (lookup type `category`: Gensets, Solar …).
  TextColumn get categoryId => text().nullable().references(Lookups, #id)();
  TextColumn get brand => text().nullable()();
  TextColumn get model => text().nullable()();
  RealColumn get priceSdg => real().nullable()();
  RealColumn get priceUsd => real().nullable()();

  /// Units on hand; null = not tracked.
  RealColumn get stockQty => real().nullable()();
  TextColumn get notes => text().nullable()();

  /// Hidden products stay on customers but are not offered for new links.
  BoolColumn get active => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// A product linked to a customer (0.6.0, schema 3): what the customer is
/// interested in, or a unit the customer owns (installed base, with serial
/// number and purchase date for warranty / service later).
@DataClassName('CustomerProduct')
@TableIndex(name: 'idx_customer_products_customer', columns: {#customerId})
@TableIndex(name: 'idx_customer_products_product', columns: {#productId})
class CustomerProducts extends Table with SyncColumns {
  @override
  String get tableName => 'customer_products';

  TextColumn get customerId => text().references(Customers, #id)();
  TextColumn get productId => text().references(Products, #id)();

  /// `interest` or `owned`.
  TextColumn get relation => text()();
  RealColumn get qty => real().withDefault(const Constant(1))();
  TextColumn get serialNo => text().nullable()();

  /// `YYYY-MM-DD`
  TextColumn get purchaseDate => text().nullable()();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Reminders: meetings, payments due, follow-up calls (0.5.0, schema 2).
/// Due date/time are Africa/Khartoum wall-clock values.
@DataClassName('Reminder')
@TableIndex(name: 'idx_reminders_due', columns: {#status, #dueDate})
@TableIndex(name: 'idx_reminders_customer', columns: {#customerId})
class Reminders extends Table with SyncColumns {
  /// Small sequential number; notification ids are derived from it.
  IntColumn get seq => integer().unique()();
  TextColumn get customerId => text().nullable().references(Customers, #id)();

  /// MEETING / PAYMENT / CALL
  TextColumn get kind => text()();
  TextColumn get title => text().nullable()();

  /// `YYYY-MM-DD`
  TextColumn get dueDate => text()();

  /// `HH:mm`
  TextColumn get dueTime => text()();
  TextColumn get location => text().nullable()();
  RealColumn get amount => real().nullable()();
  TextColumn get currency => text().nullable()();
  TextColumn get notes => text().nullable()();

  /// none / weekly / monthly
  TextColumn get repeat => text().withDefault(const Constant('none'))();

  /// Alert offsets in minutes before the due time, comma-separated
  /// (e.g. `1440,60` = 1 day and 1 hour before).
  TextColumn get alerts => text().withDefault(const Constant('1440,60'))();

  /// open / done
  TextColumn get status => text().withDefault(const Constant('open'))();
  TextColumn get doneAt => text().nullable()();

  /// Khartoum `YYYY-MM-DDTHH:mm` while snoozed.
  TextColumn get snoozedUntil => text().nullable()();

  /// The reminder this one repeats (previous occurrence).
  TextColumn get parentId => text().nullable()();
  TextColumn get interactionId =>
      text().nullable().references(Interactions, #id)();

  /// Reserved for the Customer Ledger (Phase 3): the ledger entry a
  /// payment reminder is collected against.
  TextColumn get ledgerEntryId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Customer ledger (0.8.0, schema 4): invoices, payments, credit notes and
/// opening balances. Amounts are always positive and kept in their own
/// currency; the kind says whether a row is a debit or a credit.
@DataClassName('LedgerEntry')
@TableIndex(name: 'idx_ledger_customer_date', columns: {#customerId, #entryDate})
@TableIndex(name: 'idx_ledger_date', columns: {#entryDate})
class LedgerEntries extends Table with SyncColumns {
  @override
  String get tableName => 'ledger_entries';

  /// Readable number, L-0001 …
  TextColumn get code => text().unique()();
  TextColumn get customerId => text().references(Customers, #id)();

  /// INVOICE / PAYMENT / CREDIT_NOTE / OPENING
  TextColumn get kind => text()();

  /// `YYYY-MM-DD`
  TextColumn get entryDate => text()();

  /// `YYYY-MM-DD`; debits only (null = due on [entryDate]).
  TextColumn get dueDate => text().nullable()();

  /// Invoice no., receipt no. …
  TextColumn get reference => text().nullable()();
  RealColumn get amount => real()();
  TextColumn get currency => text()();

  /// Payments: lookup type `payment_method` (Cash, Bankak, Fawry …).
  TextColumn get methodId => text().nullable().references(Lookups, #id)();
  TextColumn get chequeNo => text().nullable()();

  /// `YYYY-MM-DD`
  TextColumn get chequeDueDate => text().nullable()();
  TextColumn get productId => text().nullable().references(Products, #id)();
  TextColumn get interactionId =>
      text().nullable().references(Interactions, #id)();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// SDG per 1 USD on a date (0.8.0, schema 4). History is kept; the newest
/// date is the current rate. Used only to show approximate totals.
@DataClassName('ExchangeRate')
class ExchangeRates extends Table with SyncColumns {
  @override
  String get tableName => 'exchange_rates';

  /// `YYYY-MM-DD`
  TextColumn get rateDate => text()();
  RealColumn get sdgPerUsd => real()();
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
