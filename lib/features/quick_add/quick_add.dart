import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/router.dart';
import '../ledger/ui/ledger_entry_form_screen.dart' show ledgerSavedResult;
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';
import '../followups/ui/interaction_form_screen.dart' show followUpSavedResult;
import '../products/ui/product_form_screen.dart' show productSavedResult;
import '../reminders/ui/reminder_form_screen.dart' show reminderSavedResult;

/// One entry of the quick-add ("+") sheet. Later phases append entries
/// (e.g. record a sale).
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
    icon: Icons.edit_note,
    label: (l) => l.newFollowUp,
    route: Routes.newFollowUp(),
    isPrimary: true,
  ),
  QuickAction(
    icon: Icons.mic_none,
    label: (l) => l.voiceNote,
    route: Routes.newFollowUp(record: true),
  ),
  QuickAction(
    icon: Icons.call_outlined,
    label: (l) => l.logACall,
    route: Routes.newFollowUp(typeCode: 'PHONE_CALL'),
  ),
  QuickAction(
    icon: Icons.person_add_alt_1,
    label: (l) => l.newCustomer,
    route: Routes.newCustomer,
  ),
  QuickAction(
    icon: Icons.upload_file_outlined,
    label: (l) => l.importFromExcel,
    route: Routes.importCustomers,
  ),
  QuickAction(
    icon: Icons.alarm_add,
    label: (l) => l.newReminder,
    route: Routes.newReminder(),
  ),
  QuickAction(
    icon: Icons.payments_outlined,
    label: (l) => l.paymentReminder,
    route: Routes.newReminder(kindCode: 'PAYMENT'),
  ),
  QuickAction(
    icon: Icons.account_balance_wallet_outlined,
    label: (l) => l.recordPayment,
    route: Routes.newLedgerEntry(kindCode: 'PAYMENT'),
  ),
  QuickAction(
    icon: Icons.inventory_2_outlined,
    label: (l) => l.products,
    route: Routes.products,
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
  } else if (result == followUpSavedResult) {
    messenger.showSnackBar(SnackBar(content: Text(l.followUpSaved)));
  } else if (result == reminderSavedResult) {
    messenger.showSnackBar(SnackBar(content: Text(l.reminderSaved)));
  } else if (result == ledgerSavedResult) {
    messenger.showSnackBar(SnackBar(content: Text(l.ledgerEntrySaved)));
  } else if (result != null && result.startsWith(productSavedResult)) {
    messenger.showSnackBar(SnackBar(content: Text(l.productSaved)));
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
      child: SingleChildScrollView(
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
