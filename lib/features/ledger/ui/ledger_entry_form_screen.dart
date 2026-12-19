import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/clock.dart';
import '../../../core/dialogs.dart';
import '../../../core/ledger.dart';
import '../../../core/reminders.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/ledger_dao.dart';
import '../../../data/daos/lookups_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../followups/ui/customer_picker_sheet.dart';
import 'customer_ledger_screen.dart' show ledgerDeletedPrefix;
import 'ledger_format.dart';

/// Result returned when an entry was saved.
const ledgerSavedResult = 'ledger_saved';

/// New / edit ledger entry. Opened from a payment reminder ([reminderId])
/// it is pre-filled, and saving marks the reminder Done and links it.
class LedgerEntryFormScreen extends ConsumerStatefulWidget {
  const LedgerEntryFormScreen({
    super.key,
    this.entryId,
    this.customerId,
    this.kindCode,
    this.reminderId,
  });

  final String? entryId;
  final String? customerId;
  final String? kindCode;
  final String? reminderId;

  @override
  ConsumerState<LedgerEntryFormScreen> createState() =>
      _LedgerEntryFormScreenState();
}

class _LedgerEntryFormScreenState extends ConsumerState<LedgerEntryFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  final _chequeNo = TextEditingController();
  final _notes = TextEditingController();

  LedgerKind _kind = LedgerKind.invoice;
  Customer? _customer;
  String _date = todayIso();
  String? _dueDate;
  String? _chequeDueDate;
  String _currency = 'SDG';
  String? _methodId;
  LedgerEntry? _existing;
  bool _loading = true;
  bool _saving = false;

  bool get _isNew => widget.entryId == null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await ref.read(settingsRepositoryProvider).get();
    _currency = settings.defaultCurrency;
    final customers = ref.read(customerRepositoryProvider);
    if (_isNew) {
      _kind = LedgerKind.fromCode(widget.kindCode);
      if (widget.customerId != null) {
        _customer = await customers.getById(widget.customerId!);
      }
      if (widget.reminderId != null) {
        final r = await ref.read(remindersDaoProvider).getById(widget.reminderId!);
        if (r != null) {
          _kind = LedgerKind.payment;
          if (r.customerId != null) {
            _customer = await customers.getById(r.customerId!);
          }
          if (r.amount != null) {
            _amount.text = NumberFormat('#,##0.##', 'en').format(r.amount);
          }
          _currency = r.currency ?? _currency;
          _notes.text = r.title ?? '';
        }
      }
    } else {
      final e = await ref.read(ledgerDaoProvider).getById(widget.entryId!);
      if (e != null) {
        _existing = e;
        _kind = LedgerKind.fromCode(e.kind);
        _customer = await customers.getById(e.customerId);
        _date = e.entryDate;
        _dueDate = e.dueDate;
        _amount.text = NumberFormat('#,##0.##', 'en').format(e.amount);
        _currency = e.currency;
        _reference.text = e.reference ?? '';
        _methodId = e.methodId;
        _chequeNo.text = e.chequeNo ?? '';
        _chequeDueDate = e.chequeDueDate;
        _notes.text = e.notes ?? '';
      }
    }
    if (_methodId == null && !_kind.debit) {
      final methods =
          await ref.read(lookupsDaoProvider).getByType(LookupTypes.paymentMethod);
      if (methods.isNotEmpty) _methodId = methods.first.id;
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in [_amount, _reference, _chequeNo, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<String?> _pickDate(String? current) async {
    final d = parseIsoDate(current ?? _date);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(d.year, d.month, d.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    return picked == null ? null : isoDate(picked);
  }

  bool _isCheque(List<Lookup> methods) =>
      methods.any((m) => m.id == _methodId && m.code == 'CHEQUE');

  Future<void> _save(List<Lookup> methods) async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final l = AppLocalizations.of(context);
    if (_customer == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.chooseCustomer)));
      return;
    }
    final cheque = !_kind.debit && _isCheque(methods);
    final draft = LedgerDraft(
      customerId: _customer!.id,
      kind: _kind,
      entryDate: _date,
      amount: parseAmount(_amount.text)!,
      currency: _currency,
      dueDate: _kind.debit ? _dueDate : null,
      reference: _reference.text,
      methodId: _kind.debit ? null : _methodId,
      chequeNo: cheque ? _chequeNo.text : null,
      chequeDueDate: cheque ? _chequeDueDate : null,
      notes: _notes.text,
      productId: _existing?.productId,
      interactionId: _existing?.interactionId,
    );
    setState(() => _saving = true);
    try {
      final dao = ref.read(ledgerDaoProvider);
      if (_isNew) {
        final entry = await dao.insert(draft);
        if (widget.reminderId != null) {
          await ref
              .read(remindersDaoProvider)
              .setLedgerEntry(widget.reminderId!, entry.id);
          await ref.read(reminderRepositoryProvider).markDone(widget.reminderId!);
        }
      } else {
        await dao.update(widget.entryId!, draft);
      }
      if (mounted) context.pop(ledgerSavedResult);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l.deleteLedgerEntryTitle,
      body: l.deleteLedgerEntryBody,
      confirmLabel: l.delete,
      destructive: true,
    );
    if (!ok) return;
    await ref.read(ledgerDaoProvider).softDelete(widget.entryId!);
    if (mounted) context.pop('$ledgerDeletedPrefix${widget.entryId}');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final methods =
        ref.watch(lookupsProvider(LookupTypes.paymentMethod)).value ??
            const <Lookup>[];
    final dateFormat = DateFormat.yMMMEd(l.localeName);
    String show(String? iso, String empty) =>
        iso == null ? empty : dateFormat.format(DateTime.parse(iso));
    const gap = SizedBox(height: Space.md);

    Widget dateField(String label, String? value, String empty,
            ValueChanged<String?> onPicked,
            {bool clearable = false}) =>
        InkWell(
          borderRadius: Radii.controlAll,
          onTap: () async {
            final v = await _pickDate(value);
            if (v != null) setState(() => onPicked(v));
          },
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              prefixIcon: const Icon(Icons.calendar_today_outlined),
              suffixIcon: clearable && value != null
                  ? IconButton(
                      tooltip: l.clear,
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(() => onPicked(null)),
                    )
                  : null,
            ),
            child: Text(show(value, empty)),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? l.newLedgerEntry : l.editLedgerEntry),
        actions: [
          if (!_isNew && _existing != null)
            IconButton(
              tooltip: l.delete,
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.xl),
                children: [
                  if (_existing != null) ...[
                    Text(ltr(_existing!.code), style: theme.textTheme.labelLarge),
                    gap,
                  ],
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final k in LedgerKind.values)
                        ChoiceChip(
                          avatar: Icon(ledgerKindIcon(k), size: 18),
                          label: Text(ledgerKindLabel(l, k)),
                          selected: _kind == k,
                          onSelected: (_) => setState(() {
                            _kind = k;
                            if (!k.debit && _methodId == null && methods.isNotEmpty) {
                              _methodId = methods.first.id;
                            }
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.xs),
                  Text(_kind.debit ? l.ledgerDebitHint : l.ledgerCreditHint,
                      style: theme.textTheme.bodySmall),
                  gap,
                  InkWell(
                    borderRadius: Radii.controlAll,
                    onTap: widget.reminderId != null && _customer != null
                        ? null
                        : () async {
                            final c = await showCustomerPicker(context);
                            if (c != null) setState(() => _customer = c);
                          },
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: '${l.customer} *',
                        prefixIcon: const Icon(Icons.person_outline),
                      ),
                      child: Text(
                        _customer == null
                            ? l.chooseCustomer
                            : '${_customer!.name} · ${_customer!.code}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  gap,
                  dateField(l.date, _date, '', (v) => _date = v ?? _date),
                  gap,
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _amount,
                          decoration: InputDecoration(
                            labelText: '${l.amount} *',
                            prefixIcon: const Icon(Icons.payments_outlined),
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          validator: (v) {
                            final a = parseAmount(v);
                            if (a == null) return l.requiredField;
                            if (a.isNaN || a <= 0) return l.invalidAmount;
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      SizedBox(
                        width: 110,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: currencies.contains(_currency)
                              ? _currency
                              : currencies.first,
                          decoration: InputDecoration(labelText: l.currency),
                          items: [
                            for (final c in currencies)
                              DropdownMenuItem(value: c, child: Text(c)),
                          ],
                          onChanged: (v) =>
                              setState(() => _currency = v ?? _currency),
                        ),
                      ),
                    ],
                  ),
                  gap,
                  if (_kind.debit) ...[
                    dateField(l.dueDate, _dueDate, l.dueSameDay,
                        (v) => _dueDate = v,
                        clearable: true),
                    gap,
                  ],
                  TextFormField(
                    controller: _reference,
                    decoration: InputDecoration(
                      labelText: _kind.debit ? l.invoiceNo : l.receiptNo,
                      prefixIcon: const Icon(Icons.tag),
                    ),
                    textInputAction: TextInputAction.next,
                  ),
                  if (!_kind.debit) ...[
                    const SizedBox(height: Space.lg),
                    Text(l.paymentMethod, style: theme.textTheme.titleSmall),
                    const SizedBox(height: Space.sm),
                    Wrap(
                      spacing: Space.sm,
                      runSpacing: Space.sm,
                      children: [
                        for (final m in methods)
                          ChoiceChip(
                            label: Text(isAr ? m.labelAr : m.labelEn),
                            selected: _methodId == m.id,
                            onSelected: (on) =>
                                setState(() => _methodId = on ? m.id : null),
                          ),
                      ],
                    ),
                    if (_isCheque(methods)) ...[
                      gap,
                      TextFormField(
                        controller: _chequeNo,
                        decoration: InputDecoration(
                          labelText: l.chequeNo,
                          prefixIcon: const Icon(Icons.numbers),
                        ),
                      ),
                      gap,
                      dateField(l.chequeDueDate, _chequeDueDate, l.notSet,
                          (v) => _chequeDueDate = v,
                          clearable: true),
                    ],
                  ],
                  gap,
                  TextFormField(
                    controller: _notes,
                    decoration: InputDecoration(labelText: l.notes),
                    minLines: 2,
                    maxLines: 6,
                  ),
                ],
              ),
            ),
      bottomNavigationBar: _loading
          ? null
          : SaveBar(
              label: l.save,
              saving: _saving,
              onPressed: () => _save(methods)),
    );
  }
}
