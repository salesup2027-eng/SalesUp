import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';

/// One entry of the quick-add ("+") sheet. Later phases append entries
/// (new follow-up, voice note, log a call, record a sale).
class QuickAction {
  const QuickAction({
    required this.icon,
    required this.label,
    required this.route,
    this.isPrimary = false,
  });

  final IconData icon;
  final String Function(AppLocalizations l) label;
  final String route;
  final bool isPrimary;
}

final List<QuickAction> quickActions = [
  QuickAction(
    icon: Icons.person_add_alt_1,
    label: (l) => l.newCustomer,
    route: Routes.newCustomer,
    isPrimary: true,
  ),
];

/// With a single action the "+" opens it directly instead of a one-tile
/// sheet.
bool get quickAddOpensDirectly => quickActions.length == 1;

/// Opens [action]'s screen; shows "saved" feedback when it returns one.
Future<void> runQuickAction(BuildContext context, QuickAction action) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = AppLocalizations.of(context);
  final result = await context.push<String>(action.route);
  if (result == 'saved') {
    messenger.showSnackBar(SnackBar(content: Text(l.customerSaved)));
  }
}

/// The "+" button's behaviour.
Future<void> openQuickAdd(BuildContext context) async {
  if (quickAddOpensDirectly) {
    return runQuickAction(context, quickActions.first);
  }
  final picked = await showModalBottomSheet<QuickAction>(
    context: context,
    builder: (ctx) => const QuickAddSheet(),
  );
  if (picked != null && context.mounted) {
    await runQuickAction(context, picked);
  }
}

class QuickAddSheet extends StatelessWidget {
  const QuickAddSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
            Space.lg, 0, Space.lg, Space.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.add, style: theme.textTheme.titleLarge),
            const SizedBox(height: Space.lg),
            Wrap(
              spacing: Space.md,
              runSpacing: Space.md,
              children: [
                for (final a in quickActions)
                  SizedBox(
                    width: 96,
                    child: InkWell(
                      borderRadius: Radii.controlAll,
                      onTap: () => Navigator.of(context).pop(a),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: Space.sm),
                        child: Column(
                          children: [
                            MintIconTile(icon: a.icon, filled: a.isPrimary),
                            const SizedBox(height: Space.sm),
                            Text(
                              a.label(l),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelLarge,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
