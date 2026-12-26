import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/dialogs.dart';
import '../../../core/phone.dart';
import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/customers_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../export/export_sheet.dart' show shareXlsx, xlsxMime;
import '../../export/xlsx_polish.dart' show columnLetters;
import '../../lock/app_lock.dart';
import '../customer_import.dart';
import '../import_template.dart';
import '../sheet_reader.dart';

/// Opens the phone's file picker; returns name and content, or null when
/// cancelled. Replaced in tests.
typedef ImportFilePicker = Future<(String, Uint8List)?> Function(String title);

final importFilePickerProvider = Provider<ImportFilePicker>((ref) => _pick);

Future<(String, Uint8List)?> _pick(String title) async {
  // Any file type: phones often report .xlsx files from WhatsApp with a
  // type that a filter would hide. The content is checked after picking.
  final file = await AppLock.instance
      .suppressWhile(() => FilePicker.pickFile(dialogTitle: title));
  if (file == null) return null;
  final size = await file.length();
  if (size != null && size > maxImportFileBytes) {
    throw const SheetReadException(SheetReadProblem.tooLarge);
  }
  return (file.name, await file.readAsBytes());
}

enum _Step { start, reading, preview, done }

/// Import customers from an Excel file: choose, check, import, undo.
class CustomerImportScreen extends ConsumerStatefulWidget {
  const CustomerImportScreen({super.key});

  @override
  ConsumerState<CustomerImportScreen> createState() =>
      _CustomerImportScreenState();
}

class _CustomerImportScreenState extends ConsumerState<CustomerImportScreen> {
  _Step _step = _Step.start;
  bool _saving = false;
  String? _error;

  String _fileName = '';
  List<RawSheet> _sheets = const [];
  int _sheetIndex = 0;
  ImportLayout _layout = const ImportLayout(headerRow: -1, columns: []);
  List<Customer> _customers = const [];
  List<Lookup> _lookups = const [];
  AppSettingsData? _settings;
  ImportPlan _plan = const ImportPlan(rows: [], missingLookups: []);

  /// Ticks the user changed (row number → ticked); the rest follow the kind.
  final _ticks = <int, bool>{};
  ImportRowKind _shown = ImportRowKind.ready;
  bool _fillBlanks = false;
  bool _addLists = true;

  CustomerImportOutcome? _outcome;
  int _skipped = 0;

  RawSheet get _sheet => _sheets[_sheetIndex];

  bool _isTicked(ImportRow r) =>
      r.canAdd && (_ticks[r.rowNumber] ?? r.kind == ImportRowKind.ready);

  // ---- Actions ----

  String _problemText(AppLocalizations l, Object e) => switch (e) {
        SheetReadException(problem: SheetReadProblem.oldOrProtected) =>
          l.importOldFile,
        SheetReadException(problem: SheetReadProblem.notSpreadsheet) =>
          l.importNotExcel,
        SheetReadException(problem: SheetReadProblem.tooLarge) =>
          l.importTooLarge(maxImportRows),
        SheetReadException(problem: SheetReadProblem.csvEncoding) =>
          l.importCsvEncoding,
        SheetReadException(problem: SheetReadProblem.empty) => l.importEmpty,
        _ => l.importReadFailed('$e'),
      };

  Future<void> _choose() async {
    final l = AppLocalizations.of(context);
    final before = _step;
    try {
      final picked =
          await ref.read(importFilePickerProvider)(l.importChooseFile);
      if (picked == null || !mounted) return;
      setState(() {
        _step = _Step.reading;
        _error = null;
      });
      final sheets = await readSheetsInBackground(picked.$2);
      final db = ref.read(databaseProvider);
      final customers = await (db.select(db.customers)
            ..where((c) => c.deletedAt.isNull()))
          .get();
      final lookups = await ref.read(lookupsDaoProvider).getAll();
      final settings = await ref.read(settingsRepositoryProvider).get();
      if (!mounted) return;
      setState(() {
        _fileName = picked.$1;
        _sheets = sheets;
        _customers = customers;
        _lookups = lookups;
        _settings = settings;
        _fillBlanks = false;
        _addLists = true;
        _outcome = null;
        _useSheet(bestSheetIndex(sheets));
        _step = _Step.preview;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _problemText(l, e);
        _step = before == _Step.preview ? _Step.preview : _Step.start;
      });
    }
  }

  void _useSheet(int index) {
    _sheetIndex = index;
    _layout = detectLayout(_sheet);
    _ticks.clear();
    _rebuildPlan();
    // Open on the first group that has rows.
    _shown = const [
      ImportRowKind.ready,
      ImportRowKind.check,
      ImportRowKind.existing,
      ImportRowKind.noName,
    ].firstWhere((k) => _plan.count(k) > 0, orElse: () => ImportRowKind.ready);
  }

  void _rebuildPlan() {
    _plan = buildImportPlan(
      _sheet,
      _layout,
      existing: _customers,
      lookups: _lookups,
      createMissingLookups: _addLists,
      defaultCurrency: _settings?.defaultCurrency ?? 'SDG',
      defaultAccountManager: _settings?.userName ?? '',
    );
  }

  Future<void> _import() async {
    if (_saving) return;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final add = _plan.rows.where(_isTicked).toList();
    final fill = [
      if (_fillBlanks)
        for (final r in _plan.rows)
          if (r.kind == ImportRowKind.existing) r,
    ];
    setState(() => _saving = true);
    try {
      final outcome = await ref.read(customerRepositoryProvider).importAll(
            newCustomers: [
              for (final r in add) CustomerImportItem(r.draft, code: r.code),
            ],
            newLookups: _addLists
                ? usedLookups(_plan.missingLookups,
                    [...add, ...fill].map((r) => r.draft))
                : const [],
            fill: [for (final r in fill) (r.match!.id, r.draft)],
          );
      if (!mounted) return;
      setState(() {
        _outcome = outcome;
        _skipped = _plan.rows.length - add.length - fill.length;
        _step = _Step.done;
      });
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.importFailed('$e'))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _undo() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l.importUndoTitle,
      body: l.importUndoBody,
      confirmLabel: l.importUndo,
      destructive: true,
    );
    final outcome = _outcome;
    if (!ok || outcome == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await ref.read(customerRepositoryProvider).undoImport(outcome);
      messenger.showSnackBar(SnackBar(content: Text(l.importUndone)));
      if (mounted) {
        setState(() {
          _outcome = null;
          _step = _Step.preview;
        });
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _template({required bool share}) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    try {
      final lookups = await ref.read(lookupsDaoProvider).getAll();
      lookups.sort((a, b) => a.sort.compareTo(b.sort));
      final bytes = buildImportTemplate(lookups, arabic: arabic);
      final name = templateFileName(arabic);
      if (share) {
        await AppLock.instance.suppressWhile(
            () => shareXlsx(bytes: bytes, fileName: name, subject: name));
        return;
      }
      final uri = await AppLock.instance.suppressWhile(() =>
          FilePicker.saveFile(
            fileName: name,
            bytes: bytes,
            mimeType: xlsxMime,
            dialogTitle: l.importTemplateSave,
          ));
      if (uri != null) {
        messenger.showSnackBar(SnackBar(content: Text(l.importTemplateSaved)));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.exportFailed('$e'))));
    }
  }

  // ---- Screens ----

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ticked = _step == _Step.preview
        ? _plan.rows.where(_isTicked).length
        : 0;
    final fills =
        _fillBlanks && _plan.count(ImportRowKind.existing) > 0;
    return Scaffold(
      appBar: AppBar(title: Text(l.importCustomersTitle)),
      body: switch (_step) {
        _Step.start => _start(context),
        _Step.reading => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: Space.lg),
                Text(l.importReading),
              ],
            ),
          ),
        _Step.preview => _preview(context),
        _Step.done => _done(context),
      },
      bottomNavigationBar: _step != _Step.preview
          ? null
          : SaveBar(
              label: ticked == 0 && fills
                  ? l.importButtonFill
                  : l.importButton(ticked),
              icon: Icons.download_done,
              saving: _saving,
              onPressed:
                  _layout.hasName && (ticked > 0 || fills) ? _import : null,
            ),
    );
  }

  Widget _errorBox(BuildContext context, String text) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: Radii.controlAll,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: scheme.onErrorContainer),
          const SizedBox(width: Space.sm),
          Expanded(
            child:
                Text(text, style: TextStyle(color: scheme.onErrorContainer)),
          ),
        ],
      ),
    );
  }

  Widget _start(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final steps = [l.importStep1, l.importStep2, l.importStep3];
    return ListView(
      padding: const EdgeInsets.all(Space.lg),
      children: [
        Text(l.importIntro, style: theme.textTheme.titleLarge),
        const SizedBox(height: Space.lg),
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  foregroundColor: theme.colorScheme.onPrimaryContainer,
                  child: Text('${i + 1}'),
                ),
                const SizedBox(width: Space.md),
                Expanded(child: Text(steps[i])),
              ],
            ),
          ),
        if (_error != null) ...[
          _errorBox(context, _error!),
          const SizedBox(height: Space.md),
        ],
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: _choose,
            icon: const Icon(Icons.upload_file_outlined),
            label: Text(l.importChooseFile),
          ),
        ),
        const SizedBox(height: Space.sm),
        Text(l.importFileTypes(maxImportRows), style: muted),
        const SizedBox(height: Space.xl),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.importNoFile, style: theme.textTheme.titleMedium),
                const SizedBox(height: Space.xs),
                Text(l.importNoFileBody),
                const SizedBox(height: Space.md),
                Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _template(share: false),
                      icon: const Icon(Icons.save_alt),
                      label: Text(l.importTemplateSave),
                    ),
                    TextButton.icon(
                      onPressed: () => _template(share: true),
                      icon: const Icon(Icons.share_outlined),
                      label: Text(l.importTemplateShare),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _preview(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final rows = _plan.rows.where((r) => r.kind == _shown).toList();
    final names = {
      for (final n in _plan.missingLookups) n.label,
    };
    final canTick =
        _shown == ImportRowKind.ready || _shown == ImportRowKind.check;
    final allTicked = rows.isNotEmpty && rows.every(_isTicked);
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(Space.lg),
          sliver: SliverList.list(children: [
            if (_error != null) ...[
              _errorBox(context, _error!),
              const SizedBox(height: Space.md),
            ],
            Row(
              children: [
                const MintIconTile(icon: Icons.table_view_outlined, size: 40),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(ltr(_fileName),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium),
                ),
                IconButton(
                  tooltip: l.importChooseOther,
                  onPressed: _saving ? null : _choose,
                  icon: const Icon(Icons.folder_open_outlined),
                ),
              ],
            ),
            if (_sheets.length > 1) ...[
              const SizedBox(height: Space.md),
              DropdownButtonFormField<int>(
                key: ValueKey('sheet-$_fileName-$_sheetIndex'),
                initialValue: _sheetIndex,
                isExpanded: true,
                decoration: InputDecoration(labelText: l.importSheet),
                items: [
                  for (var i = 0; i < _sheets.length; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text(_sheets[i].name,
                          overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (i) {
                  if (i != null) setState(() => _useSheet(i));
                },
              ),
            ],
            const SizedBox(height: Space.sm),
            if (!_layout.hasName) _errorBox(context, l.importNeedName),
            _columns(context),
            if (_plan.count(ImportRowKind.existing) > 0)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.importFillBlanks),
                subtitle: Text(l.importFillBlanksSub),
                value: _fillBlanks,
                onChanged: (v) => setState(() => _fillBlanks = v),
              ),
            if (names.isNotEmpty)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.importNewLists),
                subtitle: Text(
                  l.importNewListsSub(names.join(' · ')),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                ),
                value: _addLists,
                onChanged: (v) => setState(() {
                  _addLists = v;
                  _rebuildPlan();
                }),
              ),
            const SizedBox(height: Space.sm),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                for (final (kind, text) in [
                  (ImportRowKind.ready, l.importFilterReady),
                  (ImportRowKind.existing, l.importFilterExisting),
                  (ImportRowKind.check, l.importFilterCheck),
                  (ImportRowKind.noName, l.importFilterNoName),
                ])
                  if (kind == ImportRowKind.ready || _plan.count(kind) > 0)
                    ChoiceChip(
                      label: Text('$text · ${_plan.count(kind)}'),
                      selected: _shown == kind,
                      onSelected: (_) => setState(() => _shown = kind),
                    ),
              ],
            ),
            if (canTick && rows.length > 1)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () => setState(() {
                    for (final r in rows) {
                      _ticks[r.rowNumber] = !allTicked;
                    }
                  }),
                  child:
                      Text(allTicked ? l.importSelectNone : l.importSelectAll),
                ),
              ),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.xl),
                child: Text(l.importNothing, textAlign: TextAlign.center),
              ),
          ]),
        ),
        SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (context, i) => _rowTile(context, rows[i]),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: Space.xl)),
      ],
    );
  }

  Widget _columns(BuildContext context) {
    final l = AppLocalizations.of(context);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final rows = _sheet.rows;
    final first = _layout.headerRow + 1;
    String cell(int r, int c) =>
        r >= 0 && r < rows.length && c < rows[r].length ? rows[r][c] : '';
    String sample(int c) {
      for (var r = first; r < rows.length && r < first + 200; r++) {
        if (cell(r, c).isNotEmpty) return cell(r, c);
      }
      return '';
    }

    // Columns with neither a title nor a value are not worth showing.
    final used = [
      for (var c = 0; c < _layout.columns.length; c++)
        if (cell(_layout.headerRow, c).isNotEmpty || sample(c).isNotEmpty) c,
    ];
    return ExpansionTile(
      key: ValueKey('columns-$_fileName-$_sheetIndex'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: Space.sm),
      shape: const Border(),
      initiallyExpanded: !_layout.hasName,
      title: Text(l.importColumns(_layout.matched, used.length)),
      subtitle: Text(l.importColumnsHint),
      children: [
        for (final c in used)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.xs),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cell(_layout.headerRow, c).isNotEmpty
                            ? cell(_layout.headerRow, c)
                            : l.importColumn(columnLetters(c + 1)),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Text(
                        sample(c),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: DropdownButton<ImportField?>(
                    key: ValueKey('column-$c'),
                    isExpanded: true,
                    value: _layout.columns[c],
                    items: [
                      DropdownMenuItem<ImportField?>(
                        child: Text(l.importSkipColumn,
                            overflow: TextOverflow.ellipsis),
                      ),
                      for (final f in ImportField.values)
                        DropdownMenuItem<ImportField?>(
                          value: f,
                          child: Text(importFieldLabel(f, arabic: arabic),
                              overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (f) => setState(() {
                      _layout = _layout.withColumn(c, f);
                      _ticks.clear();
                      _rebuildPlan();
                    }),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _rowTile(BuildContext context, ImportRow r) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final d = r.draft;
    final phone = d.phone != null ? formatPhoneDisplay(d.phone) : d.phoneRaw;
    final facts = [
      if (phone != null && phone.isNotEmpty) ltr(phone),
      if (d.company != null && d.company != d.name) d.company!,
      ?d.city,
    ].join(' · ');
    final m = r.match;
    final problems = [
      if (r.kind == ImportRowKind.existing && m != null)
        l.importAlreadyIn(m.name, ltr(m.code)),
      if (r.kind == ImportRowKind.check && m != null)
        l.importSamePhone(m.name, ltr(m.code)),
      if (r.duplicateOfRow != null) l.importRepeated(r.duplicateOfRow!),
      if (r.kind == ImportRowKind.noName) l.importNoNameRow,
      for (final w in r.warnings)
        switch (w) {
          ImportWarning.badPhone => l.importWarnBadPhone,
          ImportWarning.noPhone => l.importWarnNoPhone,
          ImportWarning.badDate => l.importWarnBadDate,
          ImportWarning.badCreditLimit => l.importWarnCredit,
          ImportWarning.sameName => l.importWarnSameName,
        },
    ];
    final title = Text(d.name.isEmpty ? l.importRow(r.rowNumber) : d.name);
    final subtitle = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (facts.isNotEmpty) Text(facts),
        for (final p in problems)
          Text(p, style: TextStyle(color: theme.colorScheme.primary)),
      ],
    );
    if (!r.canAdd) {
      return ListTile(
        leading: Icon(r.kind == ImportRowKind.existing
            ? Icons.how_to_reg_outlined
            : Icons.block),
        title: title,
        subtitle: subtitle,
      );
    }
    return CheckboxListTile(
      controlAffinity: ListTileControlAffinity.leading,
      value: _isTicked(r),
      onChanged: _saving
          ? null
          : (v) => setState(() => _ticks[r.rowNumber] = v ?? false),
      title: title,
      subtitle: subtitle,
    );
  }

  Widget _done(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final o = _outcome!;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MintIconTile(icon: Icons.check, size: 64, filled: true),
            const SizedBox(height: Space.lg),
            Text(l.importDoneTitle(o.createdIds.length),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge),
            if (_fillBlanks) ...[
              const SizedBox(height: Space.sm),
              Text(l.importDoneFilled(o.before.length),
                  textAlign: TextAlign.center),
            ],
            if (_skipped > 0) ...[
              const SizedBox(height: Space.sm),
              Text(l.importDoneSkipped(_skipped), textAlign: TextAlign.center),
            ],
            const SizedBox(height: Space.xl),
            FilledButton(
              onPressed: _saving
                  ? null
                  : () => context.go(Routes.customers),
              child: Text(l.importViewCustomers),
            ),
            const SizedBox(height: Space.sm),
            TextButton.icon(
              onPressed: _saving ? null : _undo,
              icon: const Icon(Icons.undo),
              label: Text(l.importUndo),
            ),
          ],
        ),
      ),
    );
  }
}
