import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/clock.dart';
import '../../../core/reminders.dart' show parseAmount;
import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/products_dao.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../providers/products_providers.dart';
import 'product_form_screen.dart' show productSavedResult;
import 'product_format.dart';
import 'products_screen.dart' show ProductTile;

/// "Products" on the customer screen: what the customer is interested in
/// and what the customer owns. Changes are saved at once (no Save needed).
class CustomerProductsSection extends ConsumerWidget {
  const CustomerProductsSection({super.key, required this.customerId});

  /// null for a customer that is not saved yet.
  final String? customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final id = customerId;
    if (id == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        child: Text(l.productsSaveFirst, style: theme.textTheme.bodyMedium),
      );
    }
    final items = ref.watch(customerProductsProvider(id)).value ?? const [];
    final interested =
        items.where((x) => x.link.relation == ProductRelation.interest);
    final owned = items.where((x) => x.link.relation == ProductRelation.owned);

    Widget group(String title, String relation,
            Iterable<CustomerProductItem> list) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Text(title, style: theme.textTheme.labelLarge),
            ),
            for (final x in list) _LinkTile(item: x),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => addCustomerProduct(context, ref,
                    customerId: id, relation: relation),
                icon: const Icon(Icons.add),
                label: Text(l.addProduct),
              ),
            ),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        group(l.interestedIn, ProductRelation.interest, interested),
        group(l.owns, ProductRelation.owned, owned),
      ],
    );
  }
}

class _LinkTile extends ConsumerWidget {
  const _LinkTile({required this.item});

  final CustomerProductItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final p = item.product;
    final link = item.link;
    final details = [
      p.code,
      ?(isAr ? item.categoryAr : item.categoryEn),
      if (link.qty != 1) '× ${formatQty(link.qty)}',
      if (link.serialNo != null) l.serialShort(ltr(link.serialNo!)),
      if (link.purchaseDate != null) ltr(link.purchaseDate!),
      if (link.relation == ProductRelation.interest &&
          formatPrices(p).isNotEmpty)
        formatPrices(p),
    ].join(' · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const MintIconTile(icon: Icons.inventory_2_outlined, size: 40),
      title: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(details),
      trailing: const Icon(Icons.edit_outlined),
      onTap: () => editCustomerProduct(context, ref, item),
    );
  }
}

/// Pick a product (or create one), then fill quantity / serial / date.
Future<void> addCustomerProduct(
  BuildContext context,
  WidgetRef ref, {
  required String customerId,
  required String relation,
}) async {
  final productId = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => const ProductPickerSheet(),
  );
  if (productId == null || !context.mounted) return;
  final dao = ref.read(productsDaoProvider);
  final product = await dao.getById(productId);
  if (product == null || !context.mounted) return;
  final details = await showModalBottomSheet<LinkDetails>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => LinkDetailsSheet(
      productName: product.name,
      initial: LinkDetails(relation: relation),
    ),
  );
  if (details == null || details.remove) return;
  await dao.addLink(
    customerId: customerId,
    productId: productId,
    relation: details.relation,
    qty: details.qty,
    serialNo: details.serialNo,
    purchaseDate: details.purchaseDate,
    notes: details.notes,
  );
}

Future<void> editCustomerProduct(
    BuildContext context, WidgetRef ref, CustomerProductItem item) async {
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final link = item.link;
  final details = await showModalBottomSheet<LinkDetails>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => LinkDetailsSheet(
      productName: item.product.name,
      canRemove: true,
      initial: LinkDetails(
        relation: link.relation,
        qty: link.qty,
        serialNo: link.serialNo,
        purchaseDate: link.purchaseDate,
        notes: link.notes,
      ),
    ),
  );
  if (details == null) return;
  final dao = ref.read(productsDaoProvider);
  if (details.remove) {
    await dao.removeLink(link.id);
    messenger.showSnackBar(SnackBar(
      content: Text(l.productRemoved),
      action: SnackBarAction(
          label: l.undo, onPressed: () => dao.restoreLink(link.id)),
    ));
    return;
  }
  await dao.updateLink(
    link.id,
    relation: details.relation,
    qty: details.qty,
    serialNo: details.serialNo,
    purchaseDate: details.purchaseDate,
    notes: details.notes,
  );
}

/// Search the offered products; "New product" opens the product form and
/// returns the new product.
class ProductPickerSheet extends ConsumerStatefulWidget {
  const ProductPickerSheet({super.key});

  @override
  ConsumerState<ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends ConsumerState<ProductPickerSheet> {
  String _search = '';

  Future<void> _create() async {
    final navigator = Navigator.of(context);
    final result = await context.push<String>(Routes.newProduct);
    if (result != null && result.startsWith('$productSavedResult:')) {
      navigator.pop(result.substring(productSavedResult.length + 1));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final items = ref.watch(productPickerProvider(_search)).value;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.lg, Space.md, Space.sm, 0),
              child: Row(
                children: [
                  Expanded(
                    child:
                        Text(l.chooseProduct, style: theme.textTheme.titleLarge),
                  ),
                  TextButton.icon(
                    onPressed: _create,
                    icon: const Icon(Icons.add),
                    label: Text(l.newProduct),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(Space.md),
              child: TextField(
                autofocus: false,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: l.searchProductsHint,
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
            ),
            Expanded(
              child: items == null
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                      ? EmptyState(
                          icon: Icons.inventory_2_outlined,
                          message:
                              _search.isEmpty ? l.noProducts : l.noResults,
                          actionLabel: l.newProduct,
                          onAction: _create,
                        )
                      : ListView.separated(
                          itemCount: items.length,
                          separatorBuilder: (context, index) =>
                              const Divider(height: 1),
                          itemBuilder: (context, index) => ProductTile(
                            item: items[index],
                            onTap: () => Navigator.of(context)
                                .pop(items[index].product.id),
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Values of the link sheet.
class LinkDetails {
  const LinkDetails({
    required this.relation,
    this.qty = 1,
    this.serialNo,
    this.purchaseDate,
    this.notes,
    this.remove = false,
  });

  final String relation;
  final double qty;
  final String? serialNo;
  final String? purchaseDate;
  final String? notes;

  /// The user pressed Remove.
  final bool remove;
}

/// Interested / Owns, quantity, serial number and purchase date (owned
/// units), notes.
class LinkDetailsSheet extends StatefulWidget {
  const LinkDetailsSheet({
    super.key,
    required this.productName,
    required this.initial,
    this.canRemove = false,
  });

  final String productName;
  final LinkDetails initial;
  final bool canRemove;

  @override
  State<LinkDetailsSheet> createState() => _LinkDetailsSheetState();
}

class _LinkDetailsSheetState extends State<LinkDetailsSheet> {
  final _formKey = GlobalKey<FormState>();
  late String _relation = widget.initial.relation;
  late final _qty = TextEditingController(
      text: NumberFormat('#,##0.##', 'en').format(widget.initial.qty));
  late final _serial = TextEditingController(text: widget.initial.serialNo);
  late final _notes = TextEditingController(text: widget.initial.notes);
  late String? _date = widget.initial.purchaseDate;

  @override
  void dispose() {
    _qty.dispose();
    _serial.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = khartoumNow();
    final initial = _date == null ? now : parseIsoDate(_date!);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(1990),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = isoDate(picked));
  }

  void _done() {
    if (!_formKey.currentState!.validate()) return;
    final owned = _relation == ProductRelation.owned;
    Navigator.of(context).pop(LinkDetails(
      relation: _relation,
      qty: parseAmount(_qty.text) ?? 1,
      serialNo: owned ? _serial.text : null,
      purchaseDate: owned ? _date : null,
      notes: _notes.text,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final owned = _relation == ProductRelation.owned;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.lg),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.productName, style: theme.textTheme.titleLarge),
              const SizedBox(height: Space.md),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(
                    value: ProductRelation.interest,
                    label: Text(l.interestedIn),
                    icon: const Icon(Icons.star_outline),
                  ),
                  ButtonSegment(
                    value: ProductRelation.owned,
                    label: Text(l.owns),
                    icon: const Icon(Icons.check_circle_outline),
                  ),
                ],
                selected: {_relation},
                onSelectionChanged: (v) => setState(() => _relation = v.first),
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                controller: _qty,
                decoration: InputDecoration(labelText: l.quantity),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                validator: (v) {
                  final q = parseAmount(v);
                  return (q == null || q.isNaN || q <= 0)
                      ? l.invalidQuantity
                      : null;
                },
              ),
              if (owned) ...[
                const SizedBox(height: Space.md),
                TextFormField(
                  controller: _serial,
                  decoration: InputDecoration(labelText: l.serialNo),
                ),
                const SizedBox(height: Space.md),
                InkWell(
                  onTap: _pickDate,
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: l.purchaseDate,
                      suffixIcon: const Icon(Icons.calendar_today),
                    ),
                    child: Text(_date ?? l.notSet),
                  ),
                ),
              ],
              const SizedBox(height: Space.md),
              TextFormField(
                controller: _notes,
                decoration: InputDecoration(labelText: l.notes),
                minLines: 1,
                maxLines: 3,
              ),
              const SizedBox(height: Space.lg),
              Row(
                children: [
                  if (widget.canRemove)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                          foregroundColor: theme.colorScheme.error),
                      onPressed: () => Navigator.of(context).pop(LinkDetails(
                          relation: _relation, remove: true)),
                      icon: const Icon(Icons.delete_outline),
                      label: Text(l.removeProduct),
                    ),
                  const Spacer(),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: _done,
                      icon: const Icon(Icons.check),
                      label: Text(l.save),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
