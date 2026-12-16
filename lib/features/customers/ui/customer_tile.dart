import 'package:flutter/material.dart';

import '../../../core/contact_actions.dart';
import '../../../core/phone.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/customers_dao.dart';
import '../../../l10n/gen/app_localizations.dart';

class CustomerTile extends StatelessWidget {
  const CustomerTile({
    super.key,
    required this.item,
    required this.today,
    this.onTap,
  });

  final CustomerListItem item;
  final String today;
  final VoidCallback? onTap;

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p.characters.first).join().toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = item.customer;
    final overdue = item.isOverdue(today);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final category = isAr ? item.categoryAr : item.categoryEn;

    final line1 = [c.code, ?category, if (c.city != null) c.city!].join(' · ');
    final line2 = [
      if (c.phone != null) ltr(formatPhoneDisplay(c.phone)),
      l.contactsCount(item.totalContacts),
      if (item.lastContact != null) l.lastContactOn(item.lastContact!),
    ].join(' · ');

    return ListTile(
      onTap: onTap,
      isThreeLine: true,
      minTileHeight: 72,
      leading: CircleAvatar(
        backgroundColor: theme.colorScheme.primaryContainer,
        foregroundColor: theme.colorScheme.onPrimaryContainer,
        child: Text(_initials(c.name)),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          if (overdue) const OverdueBadge(),
        ],
      ),
      subtitle: Text(
        '$line1\n$line2',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: _trailing(theme, overdue),
    );
  }

  Widget? _trailing(ThemeData theme, bool overdue) {
    final date = item.nextFollowUp == null
        ? null
        : Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Icon(
                Icons.event,
                size: 18,
                color: overdue
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant,
              ),
              Text(
                item.nextFollowUp!,
                style: tabular(theme.textTheme.labelSmall).copyWith(
                  color: overdue ? theme.colorScheme.error : null,
                  fontWeight: overdue ? FontWeight.bold : null,
                ),
              ),
            ],
          );
    final phone = item.customer.phone;
    final whatsapp = item.customer.whatsapp;
    if (phone == null && whatsapp == null) return date;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?date,
        ContactButtons(phone: phone, whatsapp: whatsapp),
      ],
    );
  }
}

class OverdueBadge extends StatelessWidget {
  const OverdueBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsetsDirectional.only(start: Space.sm),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: dangerTint(scheme),
        borderRadius: const BorderRadius.all(Radius.circular(6)),
      ),
      child: Text(
        AppLocalizations.of(context).overdue,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: scheme.error,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}
