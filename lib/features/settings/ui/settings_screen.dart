import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_info.dart';
import '../../../core/brand_mark.dart';
import '../../../core/customer_code.dart';
import '../../../core/dialogs.dart';
import '../../../data/daos/lookups_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../l10n/gen/app_localizations.dart';

/// Phase 1 settings: profile, language, customer codes (decision #9),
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
