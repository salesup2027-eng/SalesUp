import 'package:flutter/material.dart';

import '../../../core/ledger.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../reminders/notifications/reminder_text.dart';

String ledgerKindLabel(AppLocalizations l, LedgerKind k) => switch (k) {
      LedgerKind.invoice => l.ledgerInvoice,
      LedgerKind.payment => l.ledgerPayment,
      LedgerKind.creditNote => l.ledgerCreditNote,
      LedgerKind.opening => l.ledgerOpening,
    };

IconData ledgerKindIcon(LedgerKind k) => switch (k) {
      LedgerKind.invoice => Icons.receipt_long_outlined,
      LedgerKind.payment => Icons.payments_outlined,
      LedgerKind.creditNote => Icons.undo,
      LedgerKind.opening => Icons.flag_outlined,
    };

String agingLabel(AppLocalizations l, AgingBucket b) => switch (b) {
      AgingBucket.notDue => l.agingNotDue,
      AgingBucket.d1to30 => l.aging1to30,
      AgingBucket.d31to60 => l.aging31to60,
      AgingBucket.d61to90 => l.aging61to90,
      AgingBucket.over90 => l.agingOver90,
    };

/// "Owes 1,200 SDG" / "Credit 300 USD" / "Settled".
String balanceText(AppLocalizations l, CurrencyBalance b) {
  if (b.balance > 0) return l.balanceOwes(formatAmount(b.balance, b.currency));
  if (b.balance < 0) {
    return l.balanceCredit(formatAmount(-b.balance, b.currency));
  }
  return l.balanceSettled(b.currency);
}

/// Short line for a customer row: what is owed in each currency, or null
/// when nothing is owed.
String? owedSummary(AppLocalizations l, List<CurrencyBalance>? balances) {
  final owed = balances?.where((b) => b.balance > 0).toList() ?? const [];
  if (owed.isEmpty) return null;
  return l.balanceOwes(
      owed.map((b) => formatAmount(b.balance, b.currency)).join(' · '));
}
