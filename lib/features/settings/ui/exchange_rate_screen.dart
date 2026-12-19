import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/clock.dart';
import '../../../core/reminders.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../ledger/providers/ledger_providers.dart';

final _rateFormat = NumberFormat('#,##0.##', 'en');

/// Settings › Exchange rate: SDG per 1 USD by date. The newest date is
/// used for the "≈ in SDG" lines; amounts in the ledger never change.
class ExchangeRateScreen extends ConsumerWidget {
  const ExchangeRateScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<(String, double)>(
      context: context,
      builder: (ctx) => const _RateDialog(),
    );
    if (result == null) return;
    await ref.read(ledgerDaoProvider).addRate(result.$1, result.$2);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final rates = ref.watch(exchangeRatesProvider);
    final dateFormat = DateFormat.yMMMEd(l.localeName);
    return Scaffold(
      appBar: AppBar(title: Text(l.exchangeRate)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context, ref),
        icon: const Icon(Icons.add),
        label: Text(l.addRate),
      ),
      body: rates.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('$e')),
        data: (list) => ListView(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 96),
          children: [
            Text(l.exchangeRateHelp, style: theme.textTheme.bodyMedium),
            const SizedBox(height: Space.lg),
            if (list.isEmpty)
              EmptyState(
                icon: Icons.currency_exchange,
                message: l.noExchangeRate,
              )
            else ...[
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(Space.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.currentRate, style: theme.textTheme.labelLarge),
                      Text(
                        ltr('1 USD = ${_rateFormat.format(list.first.sdgPerUsd)} SDG'),
                        style: tabular(theme.textTheme.headlineSmall),
                      ),
                      Text(dateFormat
                          .format(DateTime.parse(list.first.rateDate))),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Space.lg),
              Text(l.rateHistory, style: theme.textTheme.titleSmall),
              for (final r in list)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.currency_exchange),
                  title: Text(ltr('${_rateFormat.format(r.sdgPerUsd)} SDG')),
                  subtitle: Text(dateFormat.format(DateTime.parse(r.rateDate))),
                  trailing: IconButton(
                    tooltip: l.delete,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final dao = ref.read(ledgerDaoProvider);
                      await dao.deleteRate(r.id);
                      messenger.showSnackBar(SnackBar(
                        content: Text(l.rateDeleted),
                        action: SnackBarAction(
                            label: l.undo,
                            onPressed: () => dao.restoreRate(r.id)),
                      ));
                    },
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RateDialog extends StatefulWidget {
  const _RateDialog();

  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  final _value = TextEditingController();
  String _date = todayIso();
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final m = MaterialLocalizations.of(context);
    return AlertDialog(
      title: Text(l.addRate),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _value,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: l.sdgPerUsd,
              errorText: _error,
            ),
          ),
          const SizedBox(height: Space.md),
          InkWell(
            borderRadius: Radii.controlAll,
            onTap: () async {
              final d = parseIsoDate(_date);
              final picked = await showDatePicker(
                context: context,
                initialDate: DateTime(d.year, d.month, d.day),
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null) setState(() => _date = isoDate(picked));
            },
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: l.date,
                prefixIcon: const Icon(Icons.calendar_today_outlined),
              ),
              child: Text(_date),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(m.cancelButtonLabel),
        ),
        FilledButton(
          onPressed: () {
            final v = parseAmount(_value.text);
            if (v == null || v.isNaN || v <= 0) {
              setState(() => _error = l.invalidAmount);
              return;
            }
            Navigator.of(context).pop((_date, v));
          },
          child: Text(m.okButtonLabel),
        ),
      ],
    );
  }
}
