import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/clock.dart';
import '../../../core/dialogs.dart';
import '../../../core/contact_actions.dart';
import '../../../core/phone.dart';
import '../../../core/reminders.dart';
import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/customers_dao.dart';
import '../../../data/daos/lookups_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../products/ui/customer_products_section.dart';
import '../../export/workbook_export_sheet.dart';
import '../../ledger/ui/customer_account_card.dart';
import 'customers_list_screen.dart' show deletedResultPrefix;

/// Add / edit customer: Excel Customers A–I, M plus the registration data
/// and classification added in 0.5.0. Required: name and one phone.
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
  final _nameAlt = TextEditingController();
  final _contactPerson = TextEditingController();
  final _jobTitle = TextEditingController();
  final _phone2 = TextEditingController();
  final _whatsapp = TextEditingController();
  final _email = TextEditingController();
  final _state = TextEditingController();
  final _address = TextEditingController();
  final _crNo = TextEditingController();
  final _taxNo = TextEditingController();
  final _creditLimit = TextEditingController();
  final _paymentTerms = TextEditingController();
  String? _sourceId;
  String? _classId;
  String? _typeId;
  String? _statusId;
  List<String> _productIds = [];
  String _creditCurrency = 'SDG';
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
    final settings = await ref.read(settingsRepositoryProvider).get();
    _creditCurrency = settings.defaultCurrency;
    if (_isNew) {
      _manager.text = settings.userName;
    } else {
      final c = await ref
          .read(customerRepositoryProvider)
          .getById(widget.customerId!);
      if (c != null) {
        _existing = c;
        _name.text = c.name;
        _phone.text = c.phoneRaw ?? formatPhoneDisplay(c.phone);
        _company.text = c.company ?? '';
        _city.text = c.city ?? '';
        _manager.text = c.accountManager ?? '';
        _notes.text = c.notes ?? '';
        _sourceId = c.sourceId;
        _dateAdded = c.dateAdded ?? _dateAdded;
        _nameAlt.text = c.nameAlt ?? '';
        _contactPerson.text = c.contactPerson ?? '';
        _jobTitle.text = c.jobTitle ?? '';
        _phone2.text = c.phone2Raw ?? formatPhoneDisplay(c.phone2);
        _whatsapp.text = c.whatsappRaw ?? formatPhoneDisplay(c.whatsapp);
        _email.text = c.email ?? '';
        _state.text = c.state ?? '';
        _address.text = c.address ?? '';
        _crNo.text = c.commercialRegNo ?? '';
        _taxNo.text = c.taxNo ?? '';
        _creditLimit.text = c.creditLimit == null
            ? ''
            : NumberFormat('#,##0.##', 'en').format(c.creditLimit);
        _creditCurrency = c.creditCurrency ?? _creditCurrency;
        _paymentTerms.text = c.paymentTerms ?? '';
        _classId = c.classId;
        _typeId = c.typeId;
        _statusId = c.statusId;
        _productIds = splitIds(c.productIds);
        if (_productIds.isEmpty && c.categoryId != null) {
          _productIds = [c.categoryId!];
        }
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _company,
      _city,
      _manager,
      _notes,
      _nameAlt,
      _contactPerson,
      _jobTitle,
      _phone2,
      _whatsapp,
      _email,
      _state,
      _address,
      _crNo,
      _taxNo,
      _creditLimit,
      _paymentTerms,
    ]) {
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
    final phone2 = normalizePhone(_phone2.text);
    final whatsapp = normalizePhone(_whatsapp.text);
    final numbers = [
      ?phone.normalized,
      ?phone2.normalized,
      ?whatsapp.normalized,
    ];
    if (numbers.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.phoneRequired)));
      return;
    }

    setState(() => _saving = true);
    try {
      final dup = await repo.findDuplicateAnyPhone(
        numbers,
        excludeId: widget.customerId,
      );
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

      final draft = CustomerDraft(
        name: _name.text,
        phone: phone.normalized,
        phoneRaw: _phone.text,
        company: _company.text,
        city: _city.text,
        categoryId: _productIds.isEmpty ? null : _productIds.first,
        sourceId: _sourceId,
        dateAdded: _dateAdded,
        accountManager: _manager.text,
        notes: _notes.text,
        nameAlt: _nameAlt.text,
        contactPerson: _contactPerson.text,
        jobTitle: _jobTitle.text,
        phone2: phone2.normalized,
        phone2Raw: _phone2.text,
        whatsapp: whatsapp.normalized,
        whatsappRaw: _whatsapp.text,
        email: _email.text,
        state: _state.text,
        address: _address.text,
        commercialRegNo: _crNo.text,
        taxNo: _taxNo.text,
        classId: _classId,
        typeId: _typeId,
        statusId: _statusId,
        productIds: _productIds,
        creditLimit: parseAmount(_creditLimit.text),
        creditCurrency: _creditCurrency,
        paymentTerms: _paymentTerms.text,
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
    List<Lookup> lookups(String type) =>
        ref.watch(lookupsProvider(type)).value ?? const <Lookup>[];
    final products = lookups(LookupTypes.category);
    final sources = lookups(LookupTypes.source);
    final classes = lookups(LookupTypes.customerClass);
    final types = lookups(LookupTypes.customerType);
    final statuses = lookups(LookupTypes.customerStatus);
    String label(Lookup x) => isAr ? x.labelAr : x.labelEn;
    final theme = Theme.of(context);
    const gap = SizedBox(height: 12);
    final waNumber = (_existing?.whatsapp?.isNotEmpty ?? false)
        ? _existing!.whatsapp
        : _existing?.phone;

    Widget section(String title) => Padding(
      padding: const EdgeInsetsDirectional.only(top: 20, bottom: 8),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );

    Widget text(
      TextEditingController c,
      String labelText, {
      TextInputType? keyboard,
      IconData? icon,
      String? helper,
      String? Function(String?)? validator,
      bool words = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        decoration: InputDecoration(
          labelText: labelText,
          helperText: helper,
          prefixIcon: icon == null ? null : Icon(icon),
        ),
        keyboardType: keyboard,
        textCapitalization: words
            ? TextCapitalization.words
            : TextCapitalization.none,
        textInputAction: TextInputAction.next,
        validator: validator,
      ),
    );

    String? phoneValidator(String? v) =>
        normalizePhone(v).valid ? null : l.invalidPhone;

    Widget choiceChips(
      List<Lookup> items,
      String? selected,
      void Function(String?) onPick,
    ) => Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        for (final x in items)
          ChoiceChip(
            label: Text(label(x)),
            selected: selected == x.id,
            onSelected: (on) => setState(() => onPick(on ? x.id : null)),
          ),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? l.newCustomer : l.editCustomer),
        actions: [
          if (!_isNew && _existing != null)
            IconButton(
              tooltip: l.newReminder,
              icon: const Icon(Icons.alarm_add),
              onPressed: () => context.push(
                Routes.newReminder(customerId: widget.customerId),
              ),
            ),
          if (!_isNew && _existing != null)
            IconButton(
              tooltip: l.newFollowUp,
              icon: const Icon(Icons.edit_note),
              onPressed: () => context.push(
                Routes.newFollowUp(customerId: widget.customerId),
              ),
            ),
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
                  Row(
                    children: [
                      Expanded(
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: l.customerCode,
                          ),
                          child: Text(
                            _existing?.code ?? l.codeAssignedOnSave,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          onTap: _pickDate,
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: l.registrationDate,
                              suffixIcon: const Icon(Icons.calendar_today),
                            ),
                            child: Text(_dateAdded),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_existing != null) ...[
                    const SizedBox(height: Space.lg),
                    CustomerAccountCard(customerId: _existing!.id),
                  ],
                  section(l.sectionBasic),
                  text(
                    _name,
                    '${l.name} *',
                    words: true,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? l.requiredField
                        : null,
                  ),
                  text(_nameAlt, l.nameOtherLanguage, words: true),
                  text(_company, l.company),
                  text(_contactPerson, l.contactPerson, words: true),
                  text(_jobTitle, l.jobTitle),
                  section(l.sectionContact),
                  text(
                    _phone,
                    '${l.phone} *',
                    keyboard: TextInputType.phone,
                    icon: Icons.phone,
                    helper: l.phoneHelper,
                    validator: phoneValidator,
                  ),
                  text(
                    _phone2,
                    l.phone2,
                    keyboard: TextInputType.phone,
                    icon: Icons.phone_outlined,
                    validator: phoneValidator,
                  ),
                  text(
                    _whatsapp,
                    l.whatsAppNumber,
                    keyboard: TextInputType.phone,
                    icon: Icons.chat_outlined,
                    helper: l.whatsAppNumberHelper,
                    validator: phoneValidator,
                  ),
                  if (_existing?.phone != null || waNumber != null) ...[
                    Row(
                      children: [
                        if (_existing?.phone != null)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () =>
                                  callPhone(context, _existing!.phone),
                              icon: const Icon(Icons.call_outlined),
                              label: Text(l.callAction),
                            ),
                          ),
                        if (_existing?.phone != null && waNumber != null)
                          const SizedBox(width: 12),
                        if (waNumber != null)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => openWhatsApp(context, waNumber),
                              icon: const Icon(Icons.chat_outlined),
                              label: Text(l.whatsAppAction),
                            ),
                          ),
                      ],
                    ),
                    gap,
                  ],
                  text(
                    _email,
                    l.email,
                    keyboard: TextInputType.emailAddress,
                    icon: Icons.alternate_email,
                    validator: (v) {
                      final t = v?.trim() ?? '';
                      if (t.isEmpty) return null;
                      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)
                          ? null
                          : l.invalidEmail;
                    },
                  ),
                  section(l.sectionAddress),
                  text(_state, l.stateLabel, words: true),
                  text(_city, l.city, words: true),
                  text(_address, l.address),
                  section(l.sectionClassification),
                  Text(l.customerClass, style: theme.textTheme.labelLarge),
                  const SizedBox(height: Space.sm),
                  choiceChips(classes, _classId, (v) => _classId = v),
                  gap,
                  Text(l.customerStatus, style: theme.textTheme.labelLarge),
                  const SizedBox(height: Space.sm),
                  choiceChips(statuses, _statusId, (v) => _statusId = v),
                  gap,
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    key: ValueKey('type-${types.length}'),
                    initialValue: types.any((t) => t.id == _typeId)
                        ? _typeId
                        : null,
                    decoration: InputDecoration(labelText: l.customerType),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(l.none),
                      ),
                      for (final t in types)
                        DropdownMenuItem<String?>(
                          value: t.id,
                          child: Text(label(t)),
                        ),
                    ],
                    onChanged: (v) => setState(() => _typeId = v),
                  ),
                  gap,
                  Text(l.productInterest, style: theme.textTheme.labelLarge),
                  const SizedBox(height: Space.sm),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final p in products)
                        FilterChip(
                          label: Text(label(p)),
                          selected: _productIds.contains(p.id),
                          onSelected: (on) => setState(() {
                            _productIds = [..._productIds];
                            on
                                ? _productIds.add(p.id)
                                : _productIds.remove(p.id);
                          }),
                        ),
                    ],
                  ),
                  section(l.products),
                  CustomerProductsSection(
                    customerId: _existing == null ? null : widget.customerId,
                  ),
                  section(l.sectionBusiness),
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    key: ValueKey('src-${sources.length}'),
                    initialValue: sources.any((s) => s.id == _sourceId)
                        ? _sourceId
                        : null,
                    decoration: InputDecoration(labelText: l.leadSource),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(l.none),
                      ),
                      for (final s in sources)
                        DropdownMenuItem<String?>(
                          value: s.id,
                          child: Text(label(s)),
                        ),
                    ],
                    onChanged: (v) => setState(() => _sourceId = v),
                  ),
                  gap,
                  text(_manager, l.assignedSalesperson, words: true),
                  text(_crNo, l.commercialRegNo),
                  text(_taxNo, l.taxNo),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: text(
                          _creditLimit,
                          l.creditLimit,
                          keyboard: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          validator: (v) => (parseAmount(v)?.isNaN ?? false)
                              ? l.invalidAmount
                              : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 110,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: currencies.contains(_creditCurrency)
                              ? _creditCurrency
                              : currencies.first,
                          decoration: InputDecoration(labelText: l.currency),
                          items: [
                            for (final c in currencies)
                              DropdownMenuItem(value: c, child: Text(c)),
                          ],
                          onChanged: (v) => setState(
                            () => _creditCurrency = v ?? _creditCurrency,
                          ),
                        ),
                      ),
                    ],
                  ),
                  text(
                    _paymentTerms,
                    l.paymentTerms,
                    helper: l.paymentTermsHelper,
                  ),
                  section(l.notes),
                  TextFormField(
                    controller: _notes,
                    decoration: InputDecoration(labelText: l.notes),
                    minLines: 2,
                    maxLines: 6,
                  ),
                  if (_existing != null) ...[
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      onPressed: () => showWorkbookExportSheet(
                        context,
                        customerId: _existing!.id,
                        customerName: _existing!.name,
                      ),
                      icon: const Icon(Icons.table_view_outlined),
                      label: Text(l.exportThisCustomer),
                    ),
                  ],
                ],
              ),
            ),
      bottomNavigationBar: _loading
          ? null
          : SaveBar(label: l.save, saving: _saving, onPressed: _save),
    );
  }
}
