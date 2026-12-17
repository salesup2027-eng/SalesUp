import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/dialogs.dart';
import '../../../core/reminders.dart' show parseAmount;
import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/lookups_dao.dart';
import '../../../data/daos/products_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../providers/products_providers.dart';
import 'product_format.dart';

const productSavedResult = 'product_saved';
const productDeletedPrefix = 'product_deleted:';

/// Add / edit a product. A saved product also lists its customers
/// (interested and owners).
class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.productId});

  final String? productId;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _nameAlt = TextEditingController();
  final _brand = TextEditingController();
  final _model = TextEditingController();
  final _priceSdg = TextEditingController();
  final _priceUsd = TextEditingController();
  final _stock = TextEditingController();
  final _notes = TextEditingController();
  String? _categoryId;
  bool _active = true;
  Product? _existing;
  bool _loading = true;
  bool _saving = false;

  bool get _isNew => widget.productId == null;

  static final _fmt = NumberFormat('#,##0.##', 'en');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_isNew) {
      final p =
          await ref.read(productsDaoProvider).getById(widget.productId!);
      if (p != null) {
        _existing = p;
        _name.text = p.name;
        _nameAlt.text = p.nameAlt ?? '';
        _brand.text = p.brand ?? '';
        _model.text = p.model ?? '';
        _priceSdg.text = p.priceSdg == null ? '' : _fmt.format(p.priceSdg);
        _priceUsd.text = p.priceUsd == null ? '' : _fmt.format(p.priceUsd);
        _stock.text = p.stockQty == null ? '' : _fmt.format(p.stockQty);
        _notes.text = p.notes ?? '';
        _categoryId = p.categoryId;
        _active = p.active;
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _nameAlt,
      _brand,
      _model,
      _priceSdg,
      _priceUsd,
      _stock,
      _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final draft = ProductDraft(
        name: _name.text,
        nameAlt: _nameAlt.text,
        categoryId: _categoryId,
        brand: _brand.text,
        model: _model.text,
        priceSdg: parseAmount(_priceSdg.text),
        priceUsd: parseAmount(_priceUsd.text),
        stockQty: parseAmount(_stock.text),
        notes: _notes.text,
        active: _active,
      );
      final dao = ref.read(productsDaoProvider);
      if (_isNew) {
        final p = await dao.insert(draft);
        if (!mounted) return;
        context.pop('$productSavedResult:${p.id}');
        return;
      }
      await dao.update(widget.productId!, draft);
      if (!mounted) return;
      context.pop(productSavedResult);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l.deleteProductTitle,
      body: l.deleteProductBody(_existing?.name ?? ''),
      confirmLabel: l.delete,
      destructive: true,
    );
    if (!ok) return;
    await ref.read(productsDaoProvider).softDelete(widget.productId!);
    if (!mounted) return;
    context.pop('$productDeletedPrefix${widget.productId}');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final categories =
        ref.watch(lookupsProvider(LookupTypes.category)).value ??
            const <Lookup>[];
    const gap = SizedBox(height: 12);

    String? amountValidator(String? v) =>
        (parseAmount(v)?.isNaN ?? false) ? l.invalidAmount : null;

    Widget field(
      TextEditingController c,
      String label, {
      bool number = false,
      String? helper,
      String? Function(String?)? validator,
      bool words = false,
    }) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextFormField(
            controller: c,
            decoration: InputDecoration(
              labelText: label,
              helperText: helper,
              helperMaxLines: 2,
            ),
            keyboardType: number
                ? const TextInputType.numberWithOptions(decimal: true)
                : null,
            textCapitalization:
                words ? TextCapitalization.words : TextCapitalization.none,
            textInputAction: TextInputAction.next,
            validator: validator ?? (number ? amountValidator : null),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? l.newProduct : l.editProduct),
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
                    decoration: InputDecoration(labelText: l.productCode),
                    child: Text(_existing?.code ?? l.codeAssignedOnSave),
                  ),
                  gap,
                  field(
                    _name,
                    '${l.productName} *',
                    words: true,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? l.requiredField
                        : null,
                  ),
                  field(_nameAlt, l.nameOtherLanguage, words: true),
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    key: ValueKey('cat-${categories.length}'),
                    initialValue: categories.any((c) => c.id == _categoryId)
                        ? _categoryId
                        : null,
                    decoration: InputDecoration(labelText: l.category),
                    items: [
                      DropdownMenuItem<String?>(
                          value: null, child: Text(l.none)),
                      for (final c in categories)
                        DropdownMenuItem<String?>(
                          value: c.id,
                          child: Text(isAr ? c.labelAr : c.labelEn),
                        ),
                    ],
                    onChanged: (v) => setState(() => _categoryId = v),
                  ),
                  gap,
                  field(_brand, l.brand, words: true),
                  field(_model, l.model),
                  field(_priceSdg, l.priceSdg, number: true),
                  field(_priceUsd, l.priceUsd, number: true),
                  field(_stock, l.stockOnHand,
                      number: true, helper: l.stockHelper),
                  TextFormField(
                    controller: _notes,
                    decoration: InputDecoration(labelText: l.notes),
                    minLines: 2,
                    maxLines: 5,
                  ),
                  gap,
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.productOffered),
                    subtitle: Text(l.productOfferedHelp),
                    value: _active,
                    onChanged: (v) => setState(() => _active = v),
                  ),
                  if (!_isNew && _existing != null)
                    _ProductCustomers(productId: _existing!.id),
                ],
              ),
            ),
      bottomNavigationBar: _loading
          ? null
          : SaveBar(label: l.save, saving: _saving, onPressed: _save),
    );
  }
}

/// Customers interested in / owning this product. Tap opens the customer.
class _ProductCustomers extends ConsumerWidget {
  const _ProductCustomers({required this.productId});

  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final items =
        ref.watch(productCustomersProvider(productId)).value ?? const [];
    final interested =
        items.where((x) => x.link.relation == ProductRelation.interest);
    final owners = items.where((x) => x.link.relation == ProductRelation.owned);

    Widget group(String title, Iterable<ProductCustomerItem> list) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: Space.md, bottom: Space.xs),
              child: Text(title, style: theme.textTheme.labelLarge),
            ),
            for (final x in list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.person_outline),
                title: Text(x.customerName),
                subtitle: Text([
                  x.customerCode,
                  if (x.link.qty != 1) '× ${formatQty(x.link.qty)}',
                  if (x.link.serialNo != null) l.serialShort(x.link.serialNo!),
                ].join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(Routes.customer(x.link.customerId)),
              ),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(top: 20),
          child: Text(
            l.customers,
            style: theme.textTheme.titleSmall
                ?.copyWith(color: theme.colorScheme.primary),
          ),
        ),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.sm),
            child: Text(l.noProductCustomers,
                style: theme.textTheme.bodyMedium),
          ),
        if (interested.isNotEmpty) group(l.interestedIn, interested),
        if (owners.isNotEmpty) group(l.owns, owners),
      ],
    );
  }
}
