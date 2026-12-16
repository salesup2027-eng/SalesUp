import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock.dart';
import '../../../core/theme.dart';
import '../../../data/daos/interactions_dao.dart';
import '../../../data/daos/lookups_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import 'lookup_label.dart';

/// Filter sheet for the follow-up log. Returns the new filter, or null.
Future<InteractionFilter?> showInteractionFilterSheet(
    BuildContext context, InteractionFilter current) {
  return showModalBottomSheet<InteractionFilter>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => InteractionFilterSheet(initial: current),
  );
}

class InteractionFilterSheet extends ConsumerStatefulWidget {
  const InteractionFilterSheet({super.key, required this.initial});

  final InteractionFilter initial;

  @override
  ConsumerState<InteractionFilterSheet> createState() =>
      _InteractionFilterSheetState();
}

class _InteractionFilterSheetState
    extends ConsumerState<InteractionFilterSheet> {
  late InteractionFilter _f = widget.initial;

  static Set<String> _toggle(Set<String> s, String id) =>
      s.contains(id) ? ({...s}..remove(id)) : {...s, id};

  Future<void> _pickRange() async {
    final now = parseIsoDate(todayIso());
    final from = _f.from != null ? parseIsoDate(_f.from!) : null;
    final to = _f.to != null ? parseIsoDate(_f.to!) : null;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: from != null && to != null
          ? DateTimeRange(
              start: DateTime(from.year, from.month, from.day),
              end: DateTime(to.year, to.month, to.day))
          : null,
      currentDate: DateTime(now.year, now.month, now.day),
    );
    if (picked != null) {
      setState(() => _f = _f.copyWith(
            from: () => isoDate(picked.start),
            to: () => isoDate(picked.end),
          ));
    }
  }

  Widget _chips(String title, List<Lookup> items, Set<String> selected,
      ValueChanged<String> onToggle) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: Space.lg, bottom: Space.sm),
          child: Text(title, style: theme.textTheme.titleSmall),
        ),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final x in items)
              FilterChip(
                label: Text(lookupLabel(context, x)),
                selected: selected.contains(x.id),
                onSelected: (_) => onToggle(x.id),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    List<Lookup> lookups(String type) =>
        ref.watch(lookupsProvider(type)).value ?? const <Lookup>[];
    final range = _f.from == null && _f.to == null
        ? l.anyDate
        : '${_f.from ?? '…'} – ${_f.to ?? '…'}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
              Space.lg, 0, Space.lg, Space.sm),
          child: Text(l.filters, style: theme.textTheme.titleLarge),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsetsDirectional.fromSTEB(
                Space.lg, 0, Space.lg, Space.lg),
            children: [
              Text(l.contactDate, style: theme.textTheme.titleSmall),
              const SizedBox(height: Space.sm),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickRange,
                      icon: const Icon(Icons.date_range),
                      label: Text(range,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  if (_f.from != null || _f.to != null)
                    IconButton(
                      tooltip: l.clear,
                      onPressed: () => setState(() =>
                          _f = _f.copyWith(from: () => null, to: () => null)),
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
              const SizedBox(height: Space.sm),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.overdueOnly),
                value: _f.overdueOnly,
                onChanged: (v) =>
                    setState(() => _f = _f.copyWith(overdueOnly: v)),
              ),
              _chips(l.status, lookups(LookupTypes.status), _f.statusIds,
                  (id) => setState(() => _f =
                      _f.copyWith(statusIds: _toggle(_f.statusIds, id)))),
              _chips(l.outcome, lookups(LookupTypes.outcome), _f.outcomeIds,
                  (id) => setState(() => _f =
                      _f.copyWith(outcomeIds: _toggle(_f.outcomeIds, id)))),
              _chips(l.contactType, lookups(LookupTypes.contactType),
                  _f.typeIds,
                  (id) => setState(() =>
                      _f = _f.copyWith(typeIds: _toggle(_f.typeIds, id)))),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                Space.lg, Space.sm, Space.lg, Space.lg),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _f = _f.cleared()
                        .copyWith(search: widget.initial.search)),
                    child: Text(l.clear),
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(_f),
                    child: Text(l.apply),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
