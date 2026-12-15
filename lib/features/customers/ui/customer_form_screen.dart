import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/clock.dart';
import '../../../core/contact_actions.dart';
import '../../../core/dialogs.dart';
import '../../../core/phone.dart';
import '../../../data/daos/customers_dao.dart';
import '../../../data/daos/lookups_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import 'customers_list_screen.dart' show deletedResultPrefix;

/// Add / edit customer (Excel Customers A–I, M).
class CustomerFormScreen extends ConsumerStatefulWidget {
  const CustomerFormScreen({super.key, this.customerId});

  final String? customerId;

  @override
  ConsumerState<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends ConsumerState<CustomerFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _company = TextEditingController();
  final _city = TextEditingController();
  final _manager = TextEditingController();
  final _notes = TextEditingController();
  String? _categoryId;
  String? _sourceId;
  String _dateAdded = todayIso();
  Customer? _existing;
  bool _loading = true;
  bool _saving = false;

  bool get _isNew => widget.customerId == null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_isNew) {
      final settings = await ref.read(settingsRepositoryProvider).get();
      _manager.text = settings.userName;
    } else {
      final c = await ref.read(customerRepositoryProvider).getById(widget.customerId!);
      if (c != null) {
        _existing = c;
        _name.text = c.name;
        _phone.text = c.phoneRaw ?? formatPhoneDisplay(c.phone);
        _company.text = c.company ?? '';
        _city.text = c.city ?? '';
        _manager.text = c.accountManager ?? '';
        _notes.text = c.notes ?? '';
        _categoryId = c.categoryId;
        _sourceId = c.sourceId;
        _dateAdded = c.dateAdded ?? _dateAdded;
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _company, _city, _manager, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final initial = parseIsoDate(_dateAdded);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _dateAdded = isoDate(picked));
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final l = AppLocalizations.of(context);
    final repo = ref.read(customerRepositoryProvider);
    final phone = normalizePhone(_phone.text);

    setState(() => _saving = true);
    try {
      if (phone.normalized != null) {
        final dup = await repo.findDuplicatePhone(phone.normalized!,
            excludeId: widget.customerId);
        if (dup != null) {
          if (!mounted) return;
          final ok = await showConfirmDialog(
            context,
            title: l.duplicatePhoneTitle,
            body: l.duplicatePhoneBody(dup.name, dup.code),
            confirmLabel: l.saveAnyway,
          );
          if (!ok) return;
        }
      }

      final draft = CustomerDraft(
        name: _name.text,
        phone: phone.normalized,
        phoneRaw: _phone.text,
        company: _company.text,
        city: _city.text,
        categoryId: _categoryId,
        sourceId: _sourceId,
        dateAdded: _dateAdded,
        accountManager: _manager.text,
        notes: _notes.text,
      );
      if (_isNew) {
        await repo.create(draft);
      } else {
        await repo.update(widget.customerId!, draft);
      }
      if (!mounted) return;
      context.pop('saved');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l.deleteCustomerTitle,
      body: l.deleteCustomerBody(_existing?.name ?? ''),
      confirmLabel: l.delete,
      destructive: true,
    );
    if (!ok) return;
    await ref.read(customerRepositoryProvider).delete(widget.customerId!);
    if (!mounted) return;
    context.pop('$deletedResultPrefix${widget.customerId}');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final categories =
        ref.watch(lookupsProvider(LookupTypes.category)).value ?? const <Lookup>[];
    final sources =
        ref.watch(lookupsProvider(LookupTypes.source)).value ?? const <Lookup>[];
    String label(Lookup x) => isAr ? x.labelAr : x.labelEn;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? l.newCustomer : l.editCustomer),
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
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  InputDecorator(
                    decoration: InputDecoration(labelText: l.customerCode),
                    child: Text(_existing?.code ?? l.codeAssignedOnSave),
                  ),
                  if (!_isNew && (_existing?.phone ?? '').isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            key: const ValueKey('form-call'),
                            onPressed: () =>
                                callCustomer(context, _existing!.phone),
                            icon: const Icon(Icons.call),
                            label: Text(l.call),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            key: const ValueKey('form-whatsapp'),
                            onPressed: () =>
                                whatsAppCustomer(context, _existing!.phone),
                            icon: const Icon(Icons.chat_outlined),
                            label: Text(l.whatsApp),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _name,
                    decoration: InputDecoration(labelText: '${l.name} *'),
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? l.requiredField : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _phone,
                    decoration: InputDecoration(
                      labelText: l.phone,
                      helperText: l.phoneHelper,
                      prefixIcon: const Icon(Icons.phone),
                    ),
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    validator: (v) => normalizePhone(v).valid ? null : l.invalidPhone,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _company,
                    decoration: InputDecoration(labelText: l.company),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _city,
                    decoration: InputDecoration(labelText: l.city),
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    key: ValueKey('cat-${categories.length}'),
                    initialValue: categories.any((c) => c.id == _categoryId)
                        ? _categoryId
                        : null,
                    decoration: InputDecoration(labelText: l.category),
                    items: [
                      DropdownMenuItem<String?>(value: null, child: Text(l.none)),
                      for (final c in categories)
                        DropdownMenuItem<String?>(value: c.id, child: Text(label(c))),
                    ],
                    onChanged: (v) => setState(() => _categoryId = v),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    key: ValueKey('src-${sources.length}'),
                    initialValue:
                        sources.any((s) => s.id == _sourceId) ? _sourceId : null,
                    decoration: InputDecoration(labelText: l.source),
                    items: [
                      DropdownMenuItem<String?>(value: null, child: Text(l.none)),
                      for (final s in sources)
                        DropdownMenuItem<String?>(value: s.id, child: Text(label(s))),
                    ],
                    onChanged: (v) => setState(() => _sourceId = v),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: _pickDate,
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: l.dateAdded,
                        suffixIcon: const Icon(Icons.calendar_today),
                      ),
                      child: Text(_dateAdded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _manager,
                    decoration: InputDecoration(labelText: l.accountManager),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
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
          : Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Material(
                elevation: 3,
                color: Theme.of(context).colorScheme.surface,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton.icon(
                        key: const ValueKey('customer-save'),
                        onPressed: _saving ? null : _save,
                        icon: _saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.check),
                        label: Text(l.save),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
