import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';

/// Days after the last backup before Home shows the amber warning.
const backupWarnAfterDays = 7;

/// Whole days since [last] (null = never), or null when never backed up.
int? daysSinceBackup(DateTime? last, DateTime now) =>
    last == null ? null : now.toUtc().difference(last.toUtc()).inDays;

/// Home: amber "Last backup: 9 days ago" (or "No backup yet") once the
/// last backup is older than a week. Tap opens Settings › Backup.
class BackupBanner extends ConsumerWidget {
  const BackupBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value;
    if (settings == null) return const SizedBox.shrink();
    final days = daysSinceBackup(settings.lastBackupAt, DateTime.now());
    if (days != null && days < backupWarnAfterDays) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final text = days == null ? l.noBackupYet : l.lastBackupDaysAgo(days);
    return Padding(
      padding: const EdgeInsets.only(top: Space.md),
      child: Material(
        color: (dark ? Brand.amberDark : Brand.amber).withValues(alpha: 0.18),
        borderRadius: Radii.controlAll,
        child: InkWell(
          borderRadius: Radii.controlAll,
          onTap: () => context.push(Routes.backup),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: Space.md, vertical: Space.md),
            child: Row(
              children: [
                Icon(Icons.backup_outlined,
                    color: dark ? Brand.amberDark : Brand.amberText),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    '$text ${l.backUpNow}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                        color: dark ? Brand.amberDark : Brand.amberText,
                        fontWeight: FontWeight.w600),
                  ),
                ),
                Icon(Icons.chevron_right,
                    color: dark ? Brand.amberDark : Brand.amberText),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
