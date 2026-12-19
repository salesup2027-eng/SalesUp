import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/ledger.dart';
import '../../../core/widgets.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../reminders/notifications/reminder_text.dart';
import '../providers/ledger_providers.dart';

/// "≈ 9,500,000 SDG at 2,500 SDG/USD (12 Dec 2026)" under per-currency
/// totals. Shown only when the totals have USD and a rate is set. Display
/// only: stored amounts never change.
class ApproxSdgLine extends ConsumerWidget {
  const ApproxSdgLine({super.key, required this.totals, this.style});

  final Map<String, double> totals;
  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rate = ref.watch(currentRateProvider).value;
    if (rate == null || (totals['USD'] ?? 0) == 0) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context);
    final others =
        totals.keys.where((c) => c != 'SDG' && c != 'USD').toList();
    final date = DateFormat.yMMMd(l.localeName)
        .format(DateTime.parse(rate.rateDate));
    var text = l.approxSdg(
      formatAmount(approxSdg(totals, rate.sdgPerUsd), 'SDG'),
      ltr(NumberFormat('#,##0.##', 'en').format(rate.sdgPerUsd)),
      date,
    );
    if (others.isNotEmpty) text = '$text ${l.approxSdgExcludes(others.join(', '))}';
    return Text(
      text,
      style: style ??
          Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }
}
