import 'dart:io';
import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clock.dart';
import '../../core/dates.dart';
import '../../core/periods.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/daos/customers_dao.dart';
import '../../data/daos/interactions_dao.dart';
import '../../data/daos/ledger_dao.dart';
import '../../data/daos/lookups_dao.dart';
import '../../data/daos/reminders_dao.dart';
import '../../data/daos/settings_dao.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../data/repositories/settings_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../data/daos/products_dao.dart';
import 'export_sheet.dart' show shareXlsx;
import 'workbook_export.dart';

/// Reads everything the workbook needs from the database.
Future<WorkbookData> loadWorkbookData(
    AppDatabase db, WorkbookOptions options) async {
  final settings = await SettingsRepository(SettingsDao(db)).get();
  final today = todayIso();
  final customers =
      await CustomersDao(db).watchList(const CustomerFilter()).first;
  final interactions = await InteractionsDao(db)
      .watchList(const InteractionFilter(), today: today)
      .first;
  final reminders = await RemindersDao(db).allForExport();
  final productsDao = ProductsDao(db);
  final products = await productsDao.list(const ProductFilter());
  final links = [
    for (final (link, product, code, name) in await productsDao.allLinks())
      LinkExportRow(
        customerId: link.customerId,
        customerCode: code,
        customerName: name,
        productCode: product.code,
        productName: product.name,
        relation: link.relation,
        qty: link.qty,
        serialNo: link.serialNo,
        purchaseDate: link.purchaseDate,
        notes: link.notes,
      ),
  ];
  final lookups = await LookupsDao(db).getAll();
  final ledger = await LedgerDao(db).allForExport();
  return WorkbookData(
    options: options,
    today: today,
    customers: customers,
    interactions: interactions,
    reminders: reminders,
    products: products,
    links: links,
    lookups: lookups,
    ledger: ledger,
    weekStart: settings.weekStart,
    weekLength: settings.weekLength,
  );
}

enum ExportPeriod { today, week, month, custom, all }

/// Opens the "Export all data to Excel" sheet. Presets: one customer,
/// statuses and classes (e.g. the chips selected on the Customers screen).
Future<void> showWorkbookExportSheet(
  BuildContext context, {
  String? customerId,
  String? customerName,
  Set<String> statusIds = const {},
  Set<String> classIds = const {},
  ExportPeriod period = ExportPeriod.all,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => WorkbookExportSheet(
      customerId: customerId,
      customerName: customerName,
      statusIds: statusIds,
      classIds: classIds,
      period: period,
    ),
  );
}

class WorkbookExportSheet extends ConsumerStatefulWidget {
  const WorkbookExportSheet({
    super.key,
    this.customerId,
    this.customerName,
    this.statusIds = const {},
    this.classIds = const {},
    this.period = ExportPeriod.all,
  });

  final String? customerId;
  final String? customerName;
  final Set<String> statusIds;
  final Set<String> classIds;
  final ExportPeriod period;

  @override
  ConsumerState<WorkbookExportSheet> createState() =>
      _WorkbookExportSheetState();
}

class _WorkbookExportSheetState extends ConsumerState<WorkbookExportSheet> {
  late ExportPeriod _period = widget.period;
  DateRange? _custom;
  late bool _oneCustomer = widget.customerId != null;
  late Set<String> _statusIds = {...widget.statusIds};
  late Set<String> _classIds = {...widget.classIds};
  String? _language;
  bool _busy = false;

  DateRange? _range(AppSettingsData? s) {
    final today = parseIsoDate(todayIso());
    final weekStart = s?.weekStart ?? DateTime.saturday;
    final weekLength = s?.weekLength ?? 7;
    return switch (_period) {
      ExportPeriod.today => periodRange(Period.today, today),
      ExportPeriod.week => periodRange(Period.week, today,
          weekStartDay: weekStart, weekLength: weekLength),
      ExportPeriod.month => periodRange(Period.month, today),
      ExportPeriod.custom => _custom,
      ExportPeriod.all => null,
    };
  }

  Future<void> _pickCustom() async {
    final today = parseIsoDate(todayIso());
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: _custom == null
          ? DateTimeRange(
              start: DateTime(today.year, today.month, 1),
              end: DateTime(today.year, today.month, today.day))
          : DateTimeRange(
              start: DateTime(_custom!.from.year, _custom!.from.month,
                  _custom!.from.day),
              end: DateTime(
                  _custom!.to.year, _custom!.to.month, _custom!.to.day)),
    );
    if (picked == null) return;
    setState(() {
      _custom = DateRange(dateOnly(picked.start), dateOnly(picked.end));
      _period = ExportPeriod.custom;
    });
  }

  Future<void> _share(String language, AppSettingsData? settings) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final box = context.findRenderObject() as RenderBox?;
    setState(() => _busy = true);
    try {
      await ref
          .read(settingsRepositoryProvider)
          .set(SettingKeys.exportLanguage, language);
      final range = _range(settings);
      final options = WorkbookOptions(
        from: range?.fromIso,
        to: range?.toIso,
        customerId: _oneCustomer ? widget.customerId : null,
        statusIds: _oneCustomer ? const {} : _statusIds,
        classIds: _oneCustomer ? const {} : _classIds,
        arabic: language == 'ar',
      );
      final data =
          await loadWorkbookData(ref.read(databaseProvider), options);
      final result = await Isolate.run(() => buildWorkbook(data));
      final name = workbookFileName(khartoumNow());
      await shareXlsx(
        bytes: result.bytes,
        fileName: name,
        subject: name,
        origin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      );
      navigator.pop();
    } on FileSystemException catch (e) {
      final full = e.osError?.errorCode == 28 ||
          (e.osError?.message.toLowerCase().contains('no space') ?? false);
      messenger.showSnackBar(SnackBar(
          content: Text(full ? l.exportStorageFull : l.exportFailed('$e'))));
      if (mounted) setState(() => _busy = false);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.exportFailed('$e'))));
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final settings = ref.watch(settingsProvider).value;
    final language = _language ?? settings?.exportLanguage ?? 'en';
    final statuses =
        ref.watch(lookupsProvider(LookupTypes.customerStatus)).value ??
            const <Lookup>[];
    final classes = ref.watch(lookupsProvider(LookupTypes.customerClass)).value ??
        const <Lookup>[];
    final range = _range(settings);
    String label(Lookup x) => isAr ? x.labelAr : x.labelEn;

    Widget title(String t) => Padding(
          padding: const EdgeInsets.only(top: Space.lg, bottom: Space.sm),
          child: Text(t, style: theme.textTheme.titleSmall),
        );

    ChoiceChip periodChip(ExportPeriod p, String text) => ChoiceChip(
          label: Text(text),
          selected: _period == p,
          onSelected: (_) => p == ExportPeriod.custom
              ? _pickCustom()
              : setState(() => _period = p),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(
            Space.lg, Space.md, Space.lg, Space.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const MintIconTile(icon: Icons.table_view_outlined, size: 40),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(l.exportAllData,
                      style: theme.textTheme.titleLarge),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            Text(l.exportWorkbookHint, style: theme.textTheme.bodyMedium),
            title(l.exportPeriod),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                periodChip(ExportPeriod.today, l.periodToday),
                periodChip(ExportPeriod.week, l.periodWeek),
                periodChip(ExportPeriod.month, l.periodMonth),
                periodChip(ExportPeriod.custom, l.periodCustom),
                periodChip(ExportPeriod.all, l.periodAll),
              ],
            ),
            if (range != null)
              Padding(
                padding: const EdgeInsets.only(top: Space.sm),
                child: Text(
                  l.exportRange(ltr(range.fromIso), ltr(range.toIso)),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            title(l.exportCustomersScope),
            if (widget.customerId != null)
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  ChoiceChip(
                    label: Text(l.onlyCustomer(widget.customerName ?? '')),
                    selected: _oneCustomer,
                    onSelected: (_) => setState(() => _oneCustomer = true),
                  ),
                  ChoiceChip(
                    label: Text(l.allCustomers),
                    selected: !_oneCustomer,
                    onSelected: (_) => setState(() => _oneCustomer = false),
                  ),
                ],
              ),
            if (!_oneCustomer) ...[
              if (widget.customerId != null) const SizedBox(height: Space.sm),
              Text(l.customerStatus, style: theme.textTheme.labelLarge),
              const SizedBox(height: Space.xs),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  for (final s in statuses)
                    FilterChip(
                      label: Text(label(s)),
                      selected: _statusIds.contains(s.id),
                      onSelected: (on) => setState(() => _statusIds = on
                          ? {..._statusIds, s.id}
                          : ({..._statusIds}..remove(s.id))),
                    ),
                ],
              ),
              const SizedBox(height: Space.sm),
              Text(l.customerClass, style: theme.textTheme.labelLarge),
              const SizedBox(height: Space.xs),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  for (final c in classes)
                    FilterChip(
                      label: Text(label(c)),
                      selected: _classIds.contains(c.id),
                      onSelected: (on) => setState(() => _classIds = on
                          ? {..._classIds, c.id}
                          : ({..._classIds}..remove(c.id))),
                    ),
                ],
              ),
            ],
            title(l.exportHeaders),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'en', label: Text(l.english)),
                ButtonSegment(value: 'ar', label: Text(l.arabic)),
              ],
              selected: {language},
              onSelectionChanged: (v) => setState(() => _language = v.first),
            ),
            const SizedBox(height: Space.lg),
            Text(
              _busy ? l.exportPreparing : l.exportShareHint,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: Space.md),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: _busy || (_period == ExportPeriod.custom && _custom == null)
                    ? null
                    : () => _share(language, settings),
                icon: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.share_outlined),
                label: Text(l.exportShare),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
