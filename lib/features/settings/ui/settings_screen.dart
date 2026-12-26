import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/app_info.dart';
import '../../../core/brand_mark.dart';
import '../../../core/customer_code.dart';
import '../../../core/dialogs.dart';
import '../../../core/reminders.dart';
import '../../../core/router.dart';
import '../../../data/daos/lookups_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../export/workbook_export_sheet.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../reminders/notifications/reminder_notifications.dart';
import 'dictation_language_sheet.dart';
import 'lookup_list_screen.dart';
import '../../lock/app_lock.dart';
import '../../ledger/providers/ledger_providers.dart';

/// Settings: profile, language, theme, follow-ups (default handled-by,
/// dictation languages: decision #8), customer codes (decision #9),
/// encryption status. Other decisions appear in the phases that use them.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final settingsAsync = ref.watch(settingsProvider);
    final repo = ref.read(settingsRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('$e')),
        data: (s) {
          final codes = s.codes;
          return ListView(
            children: [
              _Header(l.profile),
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(l.userName),
                subtitle: Text(s.userName.isEmpty ? l.notSet : s.userName),
                onTap: () async {
                  final v = await showTextInputDialog(context,
                      title: l.userName, initial: s.userName, helper: l.userNameHelper);
                  if (v != null) await repo.set(SettingKeys.userName, v.trim());
                },
              ),
              ListTile(
                leading: const Icon(Icons.language),
                title: Text(l.language),
                trailing: DropdownButton<String>(
                  value: s.language == 'ar' ? 'ar' : 'en',
                  underline: const SizedBox.shrink(),
                  items: [
                    DropdownMenuItem(value: 'en', child: Text(l.english)),
                    DropdownMenuItem(value: 'ar', child: Text(l.arabic)),
                  ],
                  onChanged: (v) {
                    if (v != null) repo.set(SettingKeys.language, v);
                  },
                ),
              ),
              ListTile(
                leading: const Icon(Icons.contrast),
                title: Text(l.theme),
                trailing: DropdownButton<String>(
                  value: const ['system', 'light', 'dark'].contains(s.themeMode)
                      ? s.themeMode
                      : 'system',
                  underline: const SizedBox.shrink(),
                  items: [
                    DropdownMenuItem(value: 'system', child: Text(l.themeSystem)),
                    DropdownMenuItem(value: 'light', child: Text(l.themeLight)),
                    DropdownMenuItem(value: 'dark', child: Text(l.themeDark)),
                  ],
                  onChanged: (v) {
                    if (v != null) repo.set(SettingKeys.themeMode, v);
                  },
                ),
              ),
              _Header(l.navFollowUps),
              ListTile(
                leading: const Icon(Icons.badge_outlined),
                title: Text(l.defaultHandledBy),
                subtitle: Text(s.defaultHandledBy.isEmpty
                    ? l.notSet
                    : s.defaultHandledBy),
                onTap: () async {
                  final v = await showTextInputDialog(context,
                      title: l.defaultHandledBy,
                      initial: s[SettingKeys.defaultHandledBy],
                      helper: l.defaultHandledByHelper);
                  if (v != null) {
                    await repo.set(SettingKeys.defaultHandledBy, v.trim());
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.record_voice_over_outlined),
                title: Text(l.dictationLanguage),
                subtitle: Text(
                    '${s.dictationDefault} · ${s.dictationLocales.join(', ')}'),
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (ctx) => const DictationLanguageSheet(),
                ),
              ),
              _Header(l.reminders),
              ListTile(
                leading: const Icon(Icons.payments_outlined),
                title: Text(l.defaultCurrency),
                trailing: DropdownButton<String>(
                  value: currencies.contains(s.defaultCurrency)
                      ? s.defaultCurrency
                      : currencies.first,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final c in currencies)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) {
                    if (v != null) repo.set(SettingKeys.defaultCurrency, v);
                  },
                ),
              ),
              ListTile(
                leading: const Icon(Icons.schedule),
                title: Text(l.defaultReminderTime),
                subtitle: Text(s.reminderTime),
                onTap: () async {
                  final (h, m) = parseHhmm(s.reminderTime);
                  final t = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: h, minute: m));
                  if (t != null) {
                    await repo.set(
                        SettingKeys.reminderTime, formatHhmm(t.hour, t.minute));
                  }
                },
              ),
              const _NotificationsTile(),
              _Header(l.account),
              const _ExchangeRateTile(),
              ListTile(
                leading: const Icon(Icons.sort),
                title: Text(l.ledgerOrder),
                trailing: DropdownButton<String>(
                  value: s.ledgerSort == 'oldest' ? 'oldest' : 'newest',
                  underline: const SizedBox.shrink(),
                  items: [
                    DropdownMenuItem(value: 'newest', child: Text(l.newestFirst)),
                    DropdownMenuItem(value: 'oldest', child: Text(l.oldestFirst)),
                  ],
                  onChanged: (v) {
                    if (v != null) repo.set(SettingKeys.ledgerSort, v);
                  },
                ),
              ),
              _Header(l.backupAndRestore),
              ListTile(
                leading: const Icon(Icons.backup_outlined),
                title: Text(l.backupAndRestore),
                subtitle: Text(s.lastBackupAt == null
                    ? l.noBackupYet
                    : l.lastBackupOn(DateFormat.yMMMd(l.localeName)
                        .format(s.lastBackupAt!.toLocal()))),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(Routes.backup),
              ),
              _Header(l.products),
              ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: Text(l.products),
                subtitle: Text(l.productsSub),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(Routes.products),
              ),
              _Header(l.importFromExcel),
              ListTile(
                leading: const Icon(Icons.upload_file_outlined),
                title: Text(l.importCustomersTitle),
                subtitle: Text(l.importCustomersSub),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(Routes.importCustomers),
              ),
              _Header(l.exportToExcel),
              ListTile(
                leading: const Icon(Icons.table_view_outlined),
                title: Text(l.exportAllData),
                subtitle: Text(l.exportAllDataSub),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showWorkbookExportSheet(context),
              ),
              _Header(l.customerLists),
              for (final type in editableLookupTypes)
                ListTile(
                  leading: const Icon(Icons.list_alt_outlined),
                  title: Text(lookupListTitle(l, type)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(Routes.lookupList(type)),
                ),
              _Header(l.customerCodes),
              ListTile(
                leading: const Icon(Icons.tag),
                title: Text(l.codePrefix),
                subtitle: Text(
                    '${codes.prefix}\n${l.codePreview(formatCustomerCode(codes.prefix, 1, codes.digits))}'),
                isThreeLine: true,
                onTap: () async {
                  final v = await showTextInputDialog(context,
                      title: l.codePrefix, initial: codes.prefix, helper: l.codePrefixNote);
                  if (v != null) {
                    await repo.set(SettingKeys.customerCodePrefix, v.trim());
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.pin_outlined),
                title: Text(l.codeDigits),
                trailing: DropdownButton<int>(
                  value: codes.digits.clamp(3, 6),
                  underline: const SizedBox.shrink(),
                  items: [
                    for (var d = 3; d <= 6; d++)
                      DropdownMenuItem(value: d, child: Text('$d')),
                  ],
                  onChanged: (v) {
                    if (v != null) repo.set(SettingKeys.codeDigits, '$v');
                  },
                ),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.category_outlined),
                title: Text(l.prefixByCategory),
                subtitle: Text(l.prefixByCategoryHelp),
                value: codes.prefixByCategory,
                onChanged: (v) => repo.set(SettingKeys.prefixByCategory, '$v'),
              ),
              if (codes.prefixByCategory) _CategoryPrefixes(codes: codes),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(l.codePrefixNote,
                    style: Theme.of(context).textTheme.bodySmall),
              ),
              _Header(l.security),
              ListenableBuilder(
                listenable: AppLock.instance,
                builder: (context, _) => ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: Text(l.appLock),
                  subtitle: Text(AppLock.instance.enabled ? l.on : l.off),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(Routes.appLock),
                ),
              ),
              const _EncryptionTile(),
              _Header(l.about),
              ListTile(
                leading: const SalesUpMark(size: 32),
                title: Text(l.appTitle),
                subtitle: Text(l.version(appVersion)),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CategoryPrefixes extends ConsumerWidget {
  const _CategoryPrefixes({required this.codes});

  final CodeSettings codes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final categories =
        ref.watch(lookupsProvider(LookupTypes.category)).value ?? const <Lookup>[];
    return Column(
      children: [
        for (final c in categories)
          ListTile(
            contentPadding: const EdgeInsetsDirectional.only(start: 72, end: 16),
            title: Text(isAr ? c.labelAr : c.labelEn),
            trailing: Text(codes.categoryPrefixes[c.code]?.isNotEmpty == true
                ? codes.categoryPrefixes[c.code]!
                : '${codes.prefix} (${l.usesDefaultPrefix})'),
            onTap: () async {
              final v = await showTextInputDialog(context,
                  title: '${l.codePrefix} – ${isAr ? c.labelAr : c.labelEn}',
                  initial: codes.categoryPrefixes[c.code] ?? '');
              if (v == null) return;
              final updated = {...codes.categoryPrefixes};
              if (v.trim().isEmpty) {
                updated.remove(c.code);
              } else {
                updated[c.code] = v.trim();
              }
              await ref.read(settingsRepositoryProvider).setCategoryPrefixes(updated);
            },
          ),
      ],
    );
  }
}

/// Notifications on/off for this app, and a test button.
class _NotificationsTile extends StatefulWidget {
  const _NotificationsTile();

  @override
  State<_NotificationsTile> createState() => _NotificationsTileState();
}

class _NotificationsTileState extends State<_NotificationsTile> {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final v = await NotificationService.instance.areEnabled();
    if (mounted) setState(() => _enabled = v);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final service = NotificationService.instance;
    final on = _enabled ?? false;
    return ListTile(
      leading: Icon(on ? Icons.notifications_active_outlined
          : Icons.notifications_off_outlined,
          color: on ? null : Theme.of(context).colorScheme.error),
      title: Text(on ? l.notificationsOn : l.notificationsOff),
      subtitle: Text(on ? l.testNotificationHint : l.notificationsOffHint),
      onTap: () async {
        if (!on) {
          await service.requestPermission();
          await _check();
        } else {
          await service.showTest(l);
        }
      },
    );
  }
}

class _ExchangeRateTile extends ConsumerWidget {
  const _ExchangeRateTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final rate = ref.watch(currentRateProvider).value;
    return ListTile(
      leading: const Icon(Icons.currency_exchange),
      title: Text(l.exchangeRate),
      subtitle: Text(rate == null
          ? l.notSet
          : '\u20661 USD = ${NumberFormat('#,##0.##', 'en').format(rate.sdgPerUsd)} SDG\u2069 · ${rate.rateDate}'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(Routes.exchangeRate),
    );
  }
}

class _EncryptionTile extends ConsumerWidget {
  const _EncryptionTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final cipher = ref.watch(cipherProvider).value;
    final ok = cipher != null && cipher.isNotEmpty;
    return ListTile(
      leading: Icon(ok ? Icons.lock : Icons.lock_open,
          color: ok ? null : Theme.of(context).colorScheme.error),
      title: Text(ok ? l.databaseEncrypted : l.databaseNotEncrypted),
      subtitle: ok ? Text(l.cipherName(cipher)) : null,
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 20, 16, 4),
      child: Text(
        text,
        style: Theme.of(context)
            .textTheme
            .titleSmall
            ?.copyWith(color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}
