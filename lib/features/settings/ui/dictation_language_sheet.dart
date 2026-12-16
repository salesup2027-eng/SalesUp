import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/theme.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../followups/voice/dictation_controller.dart';

/// Dictation languages (decision #8): the languages offered on the AR/EN
/// switch (up to three) and the default one. "Phone languages" lists every
/// speech language the phone supports.
class DictationLanguageSheet extends ConsumerStatefulWidget {
  const DictationLanguageSheet({super.key});

  @override
  ConsumerState<DictationLanguageSheet> createState() =>
      _DictationLanguageSheetState();
}

class _DictationLanguageSheetState
    extends ConsumerState<DictationLanguageSheet> {
  final _dictation = DictationController();
  List<LocaleName>? _phone;
  bool _loading = false;

  @override
  void dispose() {
    _dictation.dispose();
    super.dispose();
  }

  Future<void> _loadPhone() async {
    setState(() => _loading = true);
    final list = await _dictation.phoneLocales();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _phone = list;
    });
  }

  Future<void> _save(List<String> locales, String def) async {
    final repo = ref.read(settingsRepositoryProvider);
    await repo.set(SettingKeys.dictationLocales, locales.join(','));
    await repo.set(SettingKeys.dictationDefault, def);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = ref.watch(settingsProvider).value;
    if (s == null) return const SizedBox(height: 200);
    final locales = s.dictationLocales;
    final def = s.dictationDefault;

    return FractionallySizedBox(
      heightFactor: 0.85,
      child: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(
            Space.lg, 0, Space.lg, Space.lg),
        children: [
          Text(l.dictationLanguage, style: theme.textTheme.titleLarge),
          const SizedBox(height: Space.xs),
          Text(l.dictationLanguageHelp, style: theme.textTheme.bodyMedium),
          const SizedBox(height: Space.md),
          RadioGroup<String>(
            groupValue: def,
            onChanged: (v) {
              if (v != null) _save(locales, v);
            },
            child: Column(
              children: [
                for (final loc in locales)
                  RadioListTile<String>(
                    contentPadding: EdgeInsets.zero,
                    value: loc,
                    title: Text(loc),
                    secondary: locales.length > 1
                        ? IconButton(
                            tooltip: l.delete,
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: () {
                              final next = [...locales]..remove(loc);
                              _save(next, def == loc ? next.first : def);
                            },
                          )
                        : null,
                  ),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          if (_phone == null)
            OutlinedButton.icon(
              onPressed: _loading ? null : _loadPhone,
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.travel_explore),
              label: Text(l.phoneLanguages),
            )
          else if (_phone!.isEmpty)
            Text(l.dictationUnavailable)
          else ...[
            Text(l.phoneLanguages, style: theme.textTheme.titleSmall),
            for (final p in _phone!)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.name),
                subtitle: Text(p.localeId.replaceAll('_', '-')),
                trailing: locales.contains(p.localeId.replaceAll('_', '-'))
                    ? const Icon(Icons.check)
                    : const Icon(Icons.add),
                enabled: locales.length < 3 ||
                    locales.contains(p.localeId.replaceAll('_', '-')),
                onTap: () {
                  final id = p.localeId.replaceAll('_', '-');
                  if (locales.contains(id)) {
                    _save(locales, id);
                  } else {
                    _save([...locales, id], id);
                  }
                },
              ),
          ],
        ],
      ),
    );
  }
}
