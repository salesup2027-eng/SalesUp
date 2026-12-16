import 'package:flutter/material.dart';

import '../../../core/contact_actions.dart';
import '../../../core/theme.dart';
import '../../../data/daos/interactions_dao.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../customers/ui/customer_tile.dart' show OverdueBadge;
import 'lookup_label.dart';

/// Icon for a contact type code.
IconData contactTypeIcon(String? code) => switch (code) {
  'PHONE_CALL' => Icons.call_outlined,
  'WHATSAPP' => Icons.chat_outlined,
  'SITE_VISIT' => Icons.engineering_outlined,
  'OFFICE_VISIT' => Icons.storefront_outlined,
  'EMAIL' => Icons.email_outlined,
  'MEETING' => Icons.groups_outlined,
  'SMS' => Icons.sms_outlined,
  _ => Icons.event_note_outlined,
};

/// One follow-up in the log: customer, OVERDUE badge, log number, date,
/// type, subject, status (tap to change) and next follow-up.
class InteractionTile extends StatelessWidget {
  const InteractionTile({
    super.key,
    required this.item,
    required this.today,
    this.onTap,
    this.onStatusTap,
  });

  final InteractionListItem item;
  final String today;
  final VoidCallback? onTap;
  final VoidCallback? onStatusTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final i = item.interaction;
    final overdue = item.isOverdue(today);
    final type = pickLabel(context, item.typeEn, item.typeAr);
    final outcome = pickLabel(context, item.outcomeEn, item.outcomeAr);
    final status = pickLabel(context, item.statusEn, item.statusAr) ?? '';

    final line1 = ['#${i.logNo}', i.occurredOn, ?type].join(' · ');
    final summary = i.subject ?? i.conversation ?? i.nextAction ?? '';
    final line2 = [
      if (summary.isNotEmpty) summary.replaceAll('\n', ' '),
      ?outcome,
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            Space.lg,
            Space.md,
            Space.md,
            Space.md,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: Radii.controlAll,
                ),
                alignment: Alignment.center,
                child: Icon(
                  contactTypeIcon(item.typeCode),
                  size: 20,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.customerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        if (overdue) const OverdueBadge(),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      line1,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tabular(
                        theme.textTheme.bodySmall,
                      ).copyWith(color: scheme.onSurfaceVariant),
                    ),
                    if (line2.isNotEmpty)
                      Text(
                        line2,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    const SizedBox(height: Space.xs),
                    Wrap(
                      spacing: Space.md,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _StatusPill(
                          label: status,
                          closed: item.isClosed,
                          onTap: onStatusTap,
                        ),
                        if (i.nextFollowUp != null)
                          _IconText(
                            icon: Icons.event,
                            text: i.nextFollowUp!,
                            color: overdue ? scheme.error : null,
                            bold: overdue,
                          ),
                        if (item.voiceNotes > 0)
                          _IconText(
                            icon: Icons.mic_none,
                            text: l.voiceNotesCount(item.voiceNotes),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (item.customerPhone != null)
                ContactButtons(phone: item.customerPhone),
            ],
          ),
        ),
      ),
    );
  }
}

class _IconText extends StatelessWidget {
  const _IconText({
    required this.icon,
    required this.text,
    this.color,
    this.bold = false,
  });

  final IconData icon;
  final String text;
  final Color? color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = color ?? theme.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: c),
        const SizedBox(width: Space.xs),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tabular(
              theme.textTheme.labelMedium,
            ).copyWith(color: c, fontWeight: bold ? FontWeight.bold : null),
          ),
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.closed, this.onTap});

  final String label;
  final bool closed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bg = closed
        ? scheme.surfaceContainerHighest
        : scheme.primaryContainer;
    final fg = closed ? scheme.onSurfaceVariant : scheme.onPrimaryContainer;
    final pill = Container(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.sm,
        Space.xs,
        Space.xs,
        Space.xs,
      ),
      decoration: BoxDecoration(color: bg, borderRadius: Radii.controlAll),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 96),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(color: fg),
            ),
          ),
          if (onTap != null) Icon(Icons.expand_more, size: 16, color: fg),
        ],
      ),
    );
    if (onTap == null) return pill;
    // 48 dp touch target around the small pill.
    return InkWell(
      borderRadius: Radii.controlAll,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: 1,
          heightFactor: 1,
          child: pill,
        ),
      ),
    );
  }
}
