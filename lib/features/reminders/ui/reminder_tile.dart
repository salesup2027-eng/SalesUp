import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/reminders.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/reminders_dao.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../customers/ui/customer_tile.dart' show OverdueBadge;
import '../notifications/reminder_text.dart';
import 'reminder_actions.dart';

IconData reminderKindIcon(ReminderKind k) => switch (k) {
      ReminderKind.meeting => Icons.groups_2_outlined,
      ReminderKind.payment => Icons.payments_outlined,
      ReminderKind.call => Icons.phone_callback_outlined,
    };

class ReminderTile extends StatelessWidget {
  const ReminderTile({
    super.key,
    required this.item,
    required this.now,
    this.onTap,
    this.showMenu = true,
  });

  final ReminderListItem item;
  final DateTime now;
  final VoidCallback? onTap;
  final bool showMenu;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final r = item.reminder;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final bucket = item.bucket(now);
    final overdue = bucket == ReminderBucket.overdue;
    final when =
        '${DateFormat.MMMEd(locale).format(item.due)} ${ltr(r.dueTime)}';
    final snoozed = parseWallClockIso(r.snoozedUntil);
    final details = [
      when,
      if (r.amount != null) formatAmount(r.amount!, r.currency),
      if (r.location != null) r.location!,
      if (RepeatRule.fromCode(r.repeat) != RepeatRule.none)
        repeatLabel(l, RepeatRule.fromCode(r.repeat)),
    ].join(' · ');
    final line2 = [
      if (r.title != null) r.title!,
      if (snoozed != null && snoozed.isAfter(now))
        l.snoozedUntil(ltr(r.snoozedUntil!.replaceAll('T', ' '))),
    ].join(' · ');

    return ListTile(
      onTap: onTap,
      minTileHeight: 72,
      isThreeLine: line2.isNotEmpty,
      leading: MintIconTile(icon: reminderKindIcon(item.kind), size: 40),
      title: Row(
        children: [
          Expanded(
            child: Text(
              reminderTitle(l, item),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: item.isDone
                  ? TextStyle(
                      decoration: TextDecoration.lineThrough,
                      color: theme.colorScheme.onSurfaceVariant)
                  : null,
            ),
          ),
          if (overdue) const OverdueBadge(),
        ],
      ),
      subtitle: Text(
        line2.isEmpty ? details : '$details\n$line2',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: overdue
            ? tabular(theme.textTheme.bodyMedium)
                .copyWith(color: theme.colorScheme.error)
            : null,
      ),
      trailing: showMenu ? ReminderMenuButton(item: item) : null,
    );
  }
}
