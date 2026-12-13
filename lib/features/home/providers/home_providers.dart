import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock.dart';
import '../../../core/dates.dart';
import '../../../core/periods.dart';
import '../../../data/daos/customers_dao.dart';
import '../../../data/providers.dart';

class PeriodNotifier extends Notifier<Period> {
  @override
  Period build() => Period.month;

  void set(Period period) => state = period;
}

/// Period shown on the Home summary card.
final periodProvider =
    NotifierProvider<PeriodNotifier, Period>(PeriodNotifier.new);

final dashboardProvider = StreamProvider<DashboardCounts>((ref) {
  final period = ref.watch(periodProvider);
  final todayStr = ref.watch(todayProvider);
  final settings = ref.watch(settingsProvider).value;
  final weekStart = settings?.weekStart ?? DateTime.saturday;
  final weekLength = settings?.weekLength ?? 7;
  final today = parseIsoDate(todayStr);
  final range = periodRange(period, today,
      weekStartDay: weekStart, weekLength: weekLength);
  final week = weekRange(today, weekStartDay: weekStart, length: weekLength);
  return ref.watch(customerRepositoryProvider).watchDashboard(
        today: todayStr,
        weekEnd: week.toIso,
        periodFrom: range.fromIso,
        periodTo: range.toIso,
      );
});

/// Up to three customers with the earliest next follow-up (overdue first).
final upNextProvider = StreamProvider<List<CustomerListItem>>(
    (ref) => ref.watch(customerRepositoryProvider).watchByFollowUp(limit: 3));
