import 'package:drift/drift.dart';

import '../../core/ids.dart';
import '../repositories/settings_repository.dart';
import 'database.dart';

/// Lookup seed rows from the workbook's hidden Lists sheet:
/// (type, code, English, Arabic, isSystem).
const List<(String, String, String, String, bool)> lookupSeed = [
  ('contact_type', 'PHONE_CALL', 'Phone Call', 'مكالمة هاتفية', false),
  ('contact_type', 'WHATSAPP', 'WhatsApp', 'واتساب', false),
  ('contact_type', 'SITE_VISIT', 'Site Visit', 'زيارة موقع', false),
  ('contact_type', 'OFFICE_VISIT', 'Office Visit', 'زيارة مكتب', false),
  ('contact_type', 'EMAIL', 'Email', 'بريد إلكتروني', false),
  ('contact_type', 'MEETING', 'Meeting', 'اجتماع', false),
  ('contact_type', 'SMS', 'SMS', 'رسالة نصية', false),
  ('outcome', 'INTERESTED', 'Interested', 'مهتم', false),
  ('outcome', 'QUOTATION_SENT', 'Quotation Sent', 'تم إرسال عرض سعر', true),
  ('outcome', 'ORDER_CONFIRMED', 'Order Confirmed', 'تم تأكيد الطلب', true),
  ('outcome', 'PAYMENT_FOLLOW_UP', 'Payment Follow-up', 'متابعة الدفع', false),
  ('outcome', 'COMPLAINT', 'Complaint', 'شكوى', true),
  ('outcome', 'SERVICE_REQUEST', 'Service Request', 'طلب خدمة', false),
  ('outcome', 'NO_ANSWER', 'No Answer', 'لا يوجد رد', false),
  ('outcome', 'NOT_INTERESTED', 'Not Interested', 'غير مهتم', false),
  ('outcome', 'CALL_BACK_LATER', 'Call Back Later', 'معاودة الاتصال لاحقاً', false),
  ('status', 'OPEN', 'Open', 'مفتوح', true),
  ('status', 'IN_PROGRESS', 'In Progress', 'قيد التنفيذ', false),
  ('status', 'CLOSED', 'Closed', 'مغلق', true),
  ('category', 'GENSETS', 'Gensets', 'مولدات', false),
  ('category', 'SOLAR', 'Solar', 'طاقة شمسية', false),
  ('category', 'TRACTORS', 'Tractors', 'جرارات', false),
  ('category', 'SPARE_PARTS', 'Spare Parts', 'قطع غيار', false),
  ('category', 'SERVICE', 'Service', 'خدمة وصيانة', false),
  ('category', 'OTHER', 'Other', 'أخرى', false),
  ('source', 'REFERRAL', 'Referral', 'توصية', false),
  ('source', 'WALK_IN', 'Walk-in', 'زيارة مباشرة', false),
  ('source', 'PHONE', 'Phone', 'هاتف', false),
  ('source', 'SOCIAL_MEDIA', 'Social Media', 'وسائل التواصل', false),
  ('source', 'EXHIBITION', 'Exhibition', 'معرض', false),
  ('source', 'EXISTING_CLIENT', 'Existing Client', 'عميل حالي', false),
  ...classAndTypeSeed,
  ...customerStatusSeed,
  ...paymentMethodSeed,
];

/// Lists added in schema 2 (0.5.0) as they were then: customer class, type
/// and status. Inserted by the 1 → 2 migration; the 2 → 3 migration then
/// turns the status list into [customerStatusSeed].
const List<(String, String, String, String, bool)> lookupSeedV2 = [
  ...classAndTypeSeed,
  ('customer_status', 'LEAD', 'Lead', 'عميل محتمل', true),
  ('customer_status', 'ACTIVE', 'Active', 'نشط', true),
  ('customer_status', 'INACTIVE', 'Inactive', 'غير نشط', false),
  ('customer_status', 'LOST', 'Lost', 'مفقود', false),
];

/// Customer status since 0.6.0 (schema 3). Codes LEAD and ACTIVE are kept
/// from 0.5.0 so old customers keep their status.
const List<(String, String, String, String, bool)> customerStatusSeed = [
  ('customer_status', 'LEAD', 'Prospect', 'عميل محتمل', true),
  ('customer_status', 'CLOSING', 'Closing deal', 'إغلاق الصفقة', true),
  ('customer_status', 'ACTIVE', 'Regular customer', 'عميل دائم', true),
  ('customer_status', 'INACTIVE', 'Inactive', 'غير نشط', false),
  ('customer_status', 'LOST', 'Lost', 'مفقود', false),
];

/// Payment methods (0.8.0, schema 4). Editable in Settings.
const List<(String, String, String, String, bool)> paymentMethodSeed = [
  ('payment_method', 'CASH', 'Cash', 'نقداً', false),
  ('payment_method', 'BANKAK', 'Bankak', 'بنكك', false),
  ('payment_method', 'FAWRY', 'Fawry', 'فوري', false),
  ('payment_method', 'BANK_TRANSFER', 'Bank transfer', 'تحويل بنكي', false),
  ('payment_method', 'CHEQUE', 'Cheque', 'شيك', true),
  ('payment_method', 'OTHER', 'Other', 'أخرى', false),
];

const List<(String, String, String, String, bool)> classAndTypeSeed = [
  ('customer_class', 'A', 'Class A', 'فئة A', false),
  ('customer_class', 'B', 'Class B', 'فئة B', false),
  ('customer_class', 'C', 'Class C', 'فئة C', false),
  ('customer_type', 'INDIVIDUAL', 'Individual', 'فرد', false),
  ('customer_type', 'COMPANY', 'Company', 'شركة', false),
  ('customer_type', 'GOVERNMENT', 'Government', 'جهة حكومية', false),
  ('customer_type', 'DEALER', 'Dealer / Reseller', 'وكيل / موزع', false),
];

/// Lookup rows for [rows], numbered 1, 2, 3 … within each type.
List<LookupsCompanion> lookupCompanions(
    List<(String, String, String, String, bool)> rows) {
  final sortByType = <String, int>{};
  return [
    for (final (type, code, en, ar, system) in rows)
      LookupsCompanion.insert(
        type: type,
        code: code,
        labelEn: en,
        labelAr: ar,
        sort: Value(sortByType.update(type, (v) => v + 1, ifAbsent: () => 1)),
        isSystem: Value(system),
      ),
  ];
}

Future<void> seedDatabase(AppDatabase db) async {
  final deviceId = newId();
  DeviceIdHolder.value = deviceId;

  await db.batch((b) {
    b.insertAll(db.lookups, lookupCompanions(lookupSeed));
    b.insertAll(db.appSettings, [
      for (final e in settingDefaults.entries)
        AppSettingsCompanion.insert(settingKey: e.key, settingValue: e.value),
      AppSettingsCompanion.insert(
          settingKey: SettingKeys.deviceId, settingValue: deviceId),
    ]);
  });
}

/// Loads (or creates) this installation's device id.
Future<void> loadDeviceId(AppDatabase db) async {
  final row = await (db.select(db.appSettings)
        ..where((s) => s.settingKey.equals(SettingKeys.deviceId)))
      .getSingleOrNull();
  if (row != null) {
    DeviceIdHolder.value = row.settingValue;
    return;
  }
  final id = newId();
  DeviceIdHolder.value = id;
  await db.into(db.appSettings).insert(
      AppSettingsCompanion.insert(settingKey: SettingKeys.deviceId, settingValue: id));
}
