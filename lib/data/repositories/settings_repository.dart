import 'dart:convert';

import '../../core/customer_code.dart';
import '../../core/dates.dart';
import '../daos/settings_dao.dart';

/// Setting keys. The nine approved decisions (docs/03) each have a key and a
/// default here; nothing in the app hard-codes those values.
abstract final class SettingKeys {
  static const userName = 'user_name';
  static const defaultHandledBy = 'default_handled_by';
  static const language = 'language';
  static const themeMode = 'theme_mode';
  static const deviceId = 'device_id';
  static const lastBackupAt = 'last_backup_at';
  static const nextLogNo = 'next_log_no';

  // 1
  static const workingDays = 'working_days';
  // 2
  static const weekStart = 'week_start';
  static const weekLength = 'week_length';
  // 3
  static const monthlyBreakdown = 'monthly_breakdown';
  // 4
  static const conversionMethod = 'conversion_method';
  // 5
  static const ledgerSort = 'ledger_sort';
  // 6
  static const handledByMode = 'handled_by_mode';
  // 7
  static const reminderTime = 'reminder_time';
  static const digestTime = 'digest_time';
  static const digestEnabled = 'digest_enabled';
  // 8
  static const dictationLocales = 'dictation_locales';
  static const dictationDefault = 'dictation_default';
  // 9
  static const customerCodePrefix = 'customer_code_prefix';
  static const codeDigits = 'code_digits';
  static const prefixByCategory = 'prefix_by_category';
  static const categoryPrefixes = 'category_prefixes';

  // 0.5.0: reminders and Excel export.
  static const defaultCurrency = 'default_currency';
  static const exportLanguage = 'export_language';
  static const notificationsAsked = 'notifications_asked';

  // 0.8.0: weekly backup reminder.
  static const backupReminderEnabled = 'backup_reminder_enabled';
  static const backupReminderDay = 'backup_reminder_day';
  static const backupReminderTime = 'backup_reminder_time';
}

const Map<String, String> settingDefaults = {
  SettingKeys.userName: '',
  SettingKeys.defaultHandledBy: '',
  SettingKeys.language: 'en',
  SettingKeys.themeMode: 'system', // | light | dark
  SettingKeys.lastBackupAt: '',
  SettingKeys.nextLogNo: '1',
  SettingKeys.workingDays: '6,7,1,2,3,4', // Sat–Thu, Friday off
  SettingKeys.weekStart: '6', // Saturday
  SettingKeys.weekLength: '7',
  SettingKeys.monthlyBreakdown: 'calendar_blocks', // | saturday_weeks
  SettingKeys.conversionMethod: 'simple', // | linked
  SettingKeys.ledgerSort: 'newest', // | oldest
  SettingKeys.handledByMode: 'free_text', // | staff_list
  SettingKeys.reminderTime: '09:00',
  SettingKeys.digestTime: '08:00',
  SettingKeys.digestEnabled: 'true',
  SettingKeys.dictationLocales: 'ar-SA,en-US',
  SettingKeys.dictationDefault: 'ar-SA',
  SettingKeys.customerCodePrefix: 'C-',
  SettingKeys.codeDigits: '4',
  SettingKeys.prefixByCategory: 'false',
  SettingKeys.categoryPrefixes: '{}',
  SettingKeys.defaultCurrency: 'SDG',
  SettingKeys.exportLanguage: '', // '' = app language
  SettingKeys.notificationsAsked: 'false',
  SettingKeys.backupReminderEnabled: 'true',
  SettingKeys.backupReminderDay: '4', // Thursday (DateTime.thursday)
  SettingKeys.backupReminderTime: '18:00',
};

/// Typed view of the settings table (missing keys fall back to defaults).
class AppSettingsData {
  AppSettingsData(Map<String, String> raw)
      : _raw = {...settingDefaults, ...raw};

  final Map<String, String> _raw;

  String operator [](String key) => _raw[key] ?? '';

  String get userName => _raw[SettingKeys.userName]!;
  String get defaultHandledBy {
    final v = _raw[SettingKeys.defaultHandledBy]!;
    return v.isEmpty ? userName : v;
  }

  String get language => _raw[SettingKeys.language]!;
  String get themeMode => _raw[SettingKeys.themeMode]!;
  Set<int> get workingDays {
    final s = parseWeekdaySet(_raw[SettingKeys.workingDays]!);
    return s.isEmpty ? defaultWorkingDays : s;
  }

  int get weekStart => int.tryParse(_raw[SettingKeys.weekStart]!) ?? 6;
  int get weekLength => int.tryParse(_raw[SettingKeys.weekLength]!) ?? 7;
  String get monthlyBreakdown => _raw[SettingKeys.monthlyBreakdown]!;
  String get conversionMethod => _raw[SettingKeys.conversionMethod]!;
  String get ledgerSort => _raw[SettingKeys.ledgerSort]!;
  String get handledByMode => _raw[SettingKeys.handledByMode]!;
  String get reminderTime => _raw[SettingKeys.reminderTime]!;
  String get digestTime => _raw[SettingKeys.digestTime]!;
  bool get digestEnabled => _raw[SettingKeys.digestEnabled] == 'true';
  List<String> get dictationLocales => _raw[SettingKeys.dictationLocales]!
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  String get dictationDefault => _raw[SettingKeys.dictationDefault]!;
  String get defaultCurrency {
    final v = _raw[SettingKeys.defaultCurrency]!.trim();
    return v.isEmpty ? 'SDG' : v;
  }

  /// Excel header language: 'en' or 'ar' (defaults to the app language).
  String get exportLanguage {
    final v = _raw[SettingKeys.exportLanguage]!;
    return v == 'en' || v == 'ar' ? v : (language == 'ar' ? 'ar' : 'en');
  }

  bool get notificationsAsked => _raw[SettingKeys.notificationsAsked] == 'true';

  /// Last successful backup (UTC ISO-8601), or null.
  DateTime? get lastBackupAt =>
      DateTime.tryParse(_raw[SettingKeys.lastBackupAt] ?? '');

  bool get backupReminderEnabled =>
      _raw[SettingKeys.backupReminderEnabled] != 'false';

  /// DateTime.monday (1) … DateTime.sunday (7).
  int get backupReminderDay {
    final d = int.tryParse(_raw[SettingKeys.backupReminderDay] ?? '') ?? 4;
    return d >= 1 && d <= 7 ? d : 4;
  }

  String get backupReminderTime => _raw[SettingKeys.backupReminderTime]!;

  CodeSettings get codes {
    Map<String, String> prefixes = {};
    try {
      final decoded = jsonDecode(_raw[SettingKeys.categoryPrefixes]!);
      if (decoded is Map) {
        prefixes = decoded.map((k, v) => MapEntry('$k', '$v'));
      }
    } on FormatException {
      prefixes = {};
    }
    final digits = int.tryParse(_raw[SettingKeys.codeDigits]!) ?? 4;
    return CodeSettings(
      prefix: _raw[SettingKeys.customerCodePrefix]!,
      digits: digits.clamp(1, 8),
      prefixByCategory: _raw[SettingKeys.prefixByCategory] == 'true',
      categoryPrefixes: prefixes,
    );
  }
}

class SettingsRepository {
  SettingsRepository(this._dao);
  final SettingsDao _dao;

  Stream<AppSettingsData> watch() => _dao.watchAll().map(AppSettingsData.new);
  Future<AppSettingsData> get() async => AppSettingsData(await _dao.getAll());

  Future<void> set(String key, String value) => _dao.put(key, value);

  Future<void> setCategoryPrefixes(Map<String, String> prefixes) =>
      _dao.put(SettingKeys.categoryPrefixes, jsonEncode(prefixes));
}
