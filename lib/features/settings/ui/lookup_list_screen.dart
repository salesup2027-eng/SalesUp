import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/daos/lookups_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';

/// Title of an editable list in Settings.
String lookupListTitle(AppLocalizations l, String type) => switch (type) {
      LookupTypes.customerClass => l.customerClass,
      LookupTypes.customerType => l.customerType,
      LookupTypes.customerStatus => l.customerStatus,
      LookupTypes.category => l.productInterest,
      LookupTypes.source => l.leadSource,
      LookupTypes.paymentMethod => l.paymentMethod,
      _ => type,
    };

/// The lists that can be edited from Settings.
const editableLookupTypes = [
  LookupTypes.customerClass,
  LookupTypes.customerType,
  LookupTypes.customerStatus,
  LookupTypes.category,
  LookupTypes.source,
  LookupTypes.paymentMethod,
];

/// Edit one list: add, rename (English + Arabic), hide / show, drag to
/// reorder. Items are never deleted, so old records keep their value.
class LookupListScreen extends ConsumerWidget {
  const LookupListScreen({super.key, required this.type});

  final String type;

  Future<(String, String)?> _editDialog(BuildContext context,
      {String en = '', String ar = ''}) {
    final l = AppLocalizations.of(context);
    final enC = TextEditingController(text: en);
    final arC = TextEditingController(text: ar);
    return showDialog<(String, String)>(
      context: context,
      builder: (ctx) {
        final m = MaterialLocalizations.of(ctx);
        return AlertDialog(
          title: Text(en.isEmpty ? l.addItem : l.renameItem),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: enC,
                autofocus: true,
                decoration: InputDecoration(labelText: l.labelEnglish),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: arC,
                textDirection: TextDirection.rtl,
                decoration: InputDecoration(labelText: l.labelArabic),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(m.cancelButtonLabel),
            ),
            FilledButton(
              onPressed: () {
                if (enC.text.trim().isEmpty && arC.text.trim().isEmpty) return;
                final e = enC.text.trim().isEmpty ? arC.text : enC.text;
                Navigator.of(ctx).pop((e, arC.text));
              },
              child: Text(m.okButtonLabel),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final dao = ref.read(lookupsDaoProvider);
    final items = ref.watch(allLookupsProvider(type)).value ?? const <Lookup>[];

    return Scaffold(
      appBar: AppBar(title: Text(lookupListTitle(l, type))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final r = await _editDialog(context);
          if (r != null) await dao.add(type, en: r.$1, ar: r.$2);
        },
        icon: const Icon(Icons.add),
        label: Text(l.addItem),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(l.listEditorHelp,
                style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(
            child: ReorderableListView.builder(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: items.length,
              onReorder: (oldIndex, newIndex) {
                final ids = items.map((e) => e.id).toList();
                if (newIndex > oldIndex) newIndex--;
                ids.insert(newIndex, ids.removeAt(oldIndex));
                dao.reorder(ids);
              },
              itemBuilder: (context, i) {
                final x = items[i];
                final primary = isAr ? x.labelAr : x.labelEn;
                final secondary = isAr ? x.labelEn : x.labelAr;
                return ListTile(
                  key: ValueKey(x.id),
                  minTileHeight: 60,
                  title: Text(
                    primary,
                    style: x.active
                        ? null
                        : TextStyle(
                            color: Theme.of(context).colorScheme.outline,
                            decoration: TextDecoration.lineThrough),
                  ),
                  subtitle: Text(x.active ? secondary : '$secondary · ${l.hidden}'),
                  onTap: () async {
                    final r =
                        await _editDialog(context, en: x.labelEn, ar: x.labelAr);
                    if (r != null) await dao.rename(x.id, en: r.$1, ar: r.$2);
                  },
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch(
                        value: x.active,
                        onChanged: x.isSystem
                            ? null
                            : (v) => dao.setActive(x.id, v),
                      ),
                      ReorderableDragStartListener(
                        index: i,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.drag_handle),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
