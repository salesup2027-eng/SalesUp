import 'package:flutter/material.dart';

import '../../../core/phone.dart';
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

    final line1 = [
      c.code,
      if (c.company != null) c.company!,
      if (c.city != null) c.city!,
      if (category != null) category,
    ].join(' · ');
    final line2 = [
      if (c.phone != null) formatPhoneDisplay(c.phone),
      l.contactsCount(item.totalContacts),
      if (item.lastContact != null) l.lastContactOn(item.lastContact!),
    ].join(' · ');

    return ListTile(
      onTap: onTap,
      isThreeLine: true,
      leading: CircleAvatar(child: Text(_initials(c.name))),
      title: Row(
        children: [
          Expanded(
            child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          if (overdue) const OverdueBadge(),
        ],
      ),
      subtitle: Text('$line1\n$line2', maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: item.nextFollowUp == null
          ? null
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Icon(Icons.event,
                    size: 18,
                    color: overdue ? theme.colorScheme.error : theme.hintColor),
                Text(
                  item.nextFollowUp!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: overdue ? theme.colorScheme.error : null,
                    fontWeight: overdue ? FontWeight.bold : null,
                  ),
                ),
              ],
            ),
    );
  }
}

class OverdueBadge extends StatelessWidget {
  const OverdueBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsetsDirectional.only(start: 8),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.error,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        AppLocalizations.of(context).overdue,
        style: TextStyle(
          color: scheme.onError,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
