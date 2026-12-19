import 'clock.dart';

/// Ledger entry kinds. The code is what the database stores.
///
/// Invoice and Opening balance are debits (the customer owes more);
/// Payment and Credit note are credits (the customer owes less).
enum LedgerKind {
  invoice('INVOICE', debit: true),
  payment('PAYMENT', debit: false),
  creditNote('CREDIT_NOTE', debit: false),
  opening('OPENING', debit: true);

  const LedgerKind(this.code, {required this.debit});
  final String code;
  final bool debit;

  static LedgerKind fromCode(String? code) => LedgerKind.values
      .firstWhere((k) => k.code == code, orElse: () => LedgerKind.invoice);
}

/// Aging buckets, by days past the due date of the unpaid part of each
/// debit. [notDue] is not overdue yet.
enum AgingBucket { notDue, d1to30, d31to60, d61to90, over90 }

AgingBucket agingBucketFor(int daysPastDue) {
  if (daysPastDue <= 0) return AgingBucket.notDue;
  if (daysPastDue <= 30) return AgingBucket.d1to30;
  if (daysPastDue <= 60) return AgingBucket.d31to60;
  if (daysPastDue <= 90) return AgingBucket.d61to90;
  return AgingBucket.over90;
}

/// The fields of a ledger row the balance logic needs.
class LedgerLine {
  const LedgerLine({
    required this.kind,
    required this.amount,
    required this.currency,
    required this.entryDate,
    this.dueDate,
  });

  final LedgerKind kind;

  /// Always positive; [kind] says whether it is a debit or a credit.
  final double amount;
  final String currency;

  /// `YYYY-MM-DD`
  final String entryDate;

  /// `YYYY-MM-DD`; null = due on [entryDate].
  final String? dueDate;

  String get effectiveDue =>
      (dueDate == null || dueDate!.isEmpty) ? entryDate : dueDate!;
}

/// Balance of one customer in one currency.
class CurrencyBalance {
  CurrencyBalance(this.currency);

  final String currency;
  double debits = 0;
  double credits = 0;

  /// Unpaid debits per aging bucket (after credits are applied).
  final Map<AgingBucket, double> aging = {
    for (final b in AgingBucket.values) b: 0,
  };

  /// Positive = the customer owes; negative = the customer has credit.
  double get balance => _round(debits - credits);

  /// Unpaid amount whose due date has passed.
  double get overdue => _round(aging.entries
      .where((e) => e.key != AgingBucket.notDue)
      .fold(0.0, (s, e) => s + e.value));
}

double _round(double v) => (v * 100).roundToDouble() / 100;

/// Balance per currency for one customer's entries (deleted ones must be
/// left out by the caller), sorted by currency with SDG and USD first.
///
/// Credits pay the debits with the earliest due date first (then the
/// earliest entry date), so the overdue amount is the oldest unpaid money.
/// Currencies are never mixed or converted.
List<CurrencyBalance> computeBalances(Iterable<LedgerLine> lines,
    {required String today}) {
  final byCurrency = <String, List<LedgerLine>>{};
  for (final l in lines) {
    if (l.amount <= 0) continue;
    byCurrency.putIfAbsent(l.currency, () => []).add(l);
  }
  final todayDate = parseIsoDate(today);
  final result = <CurrencyBalance>[];
  for (final entry in byCurrency.entries) {
    final b = CurrencyBalance(entry.key);
    final debits = entry.value.where((l) => l.kind.debit).toList()
      ..sort((x, y) {
        final c = x.effectiveDue.compareTo(y.effectiveDue);
        return c != 0 ? c : x.entryDate.compareTo(y.entryDate);
      });
    var credit = 0.0;
    for (final l in entry.value) {
      if (l.kind.debit) {
        b.debits += l.amount;
      } else {
        b.credits += l.amount;
        credit += l.amount;
      }
    }
    for (final d in debits) {
      final used = credit >= d.amount ? d.amount : credit;
      credit -= used;
      final unpaid = d.amount - used;
      if (unpaid <= 0.004) continue;
      final days =
          todayDate.difference(parseIsoDate(d.effectiveDue)).inDays;
      final bucket = agingBucketFor(days);
      b.aging[bucket] = _round(b.aging[bucket]! + unpaid);
    }
    result.add(b);
  }
  result.sort((a, b) => currencyOrder(a.currency, b.currency));
  return result;
}

/// SDG first, then USD, then the rest alphabetically.
int currencyOrder(String a, String b) {
  int rank(String c) => c == 'SDG' ? 0 : (c == 'USD' ? 1 : 2);
  final r = rank(a).compareTo(rank(b));
  return r != 0 ? r : a.compareTo(b);
}

/// Totals over many customers: what is owed (positive balances only) and
/// what is overdue, per currency.
class ReceivableTotals {
  const ReceivableTotals({
    this.owed = const {},
    this.overdue = const {},
    this.customersOwing = 0,
  });

  final Map<String, double> owed;
  final Map<String, double> overdue;
  final int customersOwing;

  bool get isEmpty => owed.isEmpty;
}

ReceivableTotals sumReceivables(Iterable<List<CurrencyBalance>> customers) {
  final owed = <String, double>{};
  final overdue = <String, double>{};
  var owing = 0;
  for (final balances in customers) {
    var any = false;
    for (final b in balances) {
      if (b.balance > 0) {
        any = true;
        owed.update(b.currency, (v) => _round(v + b.balance),
            ifAbsent: () => b.balance);
      }
      if (b.overdue > 0) {
        overdue.update(b.currency, (v) => _round(v + b.overdue),
            ifAbsent: () => b.overdue);
      }
    }
    if (any) owing++;
  }
  Map<String, double> sorted(Map<String, double> m) => {
        for (final k in (m.keys.toList()..sort(currencyOrder))) k: m[k]!,
      };
  return ReceivableTotals(
      owed: sorted(owed), overdue: sorted(overdue), customersOwing: owing);
}

/// Approximate total in SDG: SDG amounts plus USD amounts times
/// [sdgPerUsd]. Other currencies are left out, so callers must say so.
/// Display only; stored amounts are never converted.
double approxSdg(Map<String, double> totals, double sdgPerUsd) =>
    (totals['SDG'] ?? 0) + (totals['USD'] ?? 0) * sdgPerUsd;
