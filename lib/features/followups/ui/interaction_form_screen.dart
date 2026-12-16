import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/clock.dart';
import '../../../core/dialogs.dart';
import '../../../core/followup.dart';
import '../../../core/phone.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/interactions_dao.dart';
import '../../../data/daos/lookups_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../voice/dictation_controller.dart';
import '../voice/voice_note_tile.dart';
import '../voice/voice_recorder_sheet.dart';
import '../voice/voice_storage.dart';
import 'customer_picker_sheet.dart';
import 'lookup_label.dart';

/// Pop result of the form after a save or a delete.
const followUpSavedResult = 'followup_saved';
const followUpDeletedPrefix = 'followup_deleted:';

/// Add / edit one follow-up (Excel Follow-Up Log row; docs/03 screen 6).
class InteractionFormScreen extends ConsumerStatefulWidget {
  const InteractionFormScreen({
    super.key,
    this.interactionId,
    this.customerId,
    this.typeCode,
    this.startRecording = false,
  });

  final String? interactionId;

  /// Pre-selected customer (new follow-up only).
  final String? customerId;

  /// Pre-selected contact type code, e.g. PHONE_CALL (new only).
  final String? typeCode;

  /// Opens the voice recorder as soon as the form is ready.
  final bool startRecording;

  @override
  ConsumerState<InteractionFormScreen> createState() =>
      _InteractionFormScreenState();
}

class _InteractionFormScreenState extends ConsumerState<InteractionFormScreen> {
  final _subject = TextEditingController();
  final _conversation = TextEditingController();
  final _nextAction = TextEditingController();
  final _handledBy = TextEditingController();
  final _dictation = DictationController();

  Customer? _customer;
  String _occurredOn = todayIso();
  String? _occurredTime = nowTimeHm();
  String? _typeId;
  String? _outcomeId;
  String? _statusId;
  String? _nextFollowUp;
  String _dictationLocale = 'ar-SA';
  List<String> _dictationLocales = const ['ar-SA', 'en-US'];

  Interaction? _existing;
  final List<VoiceNoteDraft> _voiceNotes = [];
  final Set<String> _removedNoteIds = {};

  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  bool _customerError = false;

  bool get _isNew => widget.interactionId == null;

  @override
  void initState() {
    super.initState();
    _dictation.addListener(_onDictation);
    _load();
  }

  void _onDictation() {
    if (!mounted) return;
    setState(() {});
    final problem = _dictation.problem;
    if (problem != null) _showDictationProblem(problem);
  }

  Future<void> _load() async {
    final settings = await ref.read(settingsRepositoryProvider).get();
    final lookups = ref.read(lookupsDaoProvider);
    _dictationLocales = settings.dictationLocales.isEmpty
        ? const ['ar-SA', 'en-US']
        : settings.dictationLocales;
    _dictationLocale = _dictationLocales.contains(settings.dictationDefault)
        ? settings.dictationDefault
        : _dictationLocales.first;

    if (_isNew) {
      _handledBy.text = settings.defaultHandledBy;
      _statusId = (await lookups.getByCode(LookupTypes.status, 'OPEN'))?.id;
      _typeId = (await lookups.getByCode(
              LookupTypes.contactType, widget.typeCode ?? 'PHONE_CALL'))
          ?.id;
      if (widget.customerId != null) {
        _customer =
            await ref.read(customerRepositoryProvider).getById(widget.customerId!);
      }
    } else {
      final repo = ref.read(interactionRepositoryProvider);
      final i = await repo.getById(widget.interactionId!);
      if (i != null) {
        _existing = i;
        _customer = await ref.read(customerRepositoryProvider).getById(i.customerId);
        _occurredOn = i.occurredOn;
        _occurredTime = i.occurredTime;
        _typeId = i.contactTypeId;
        _subject.text = i.subject ?? '';
        _conversation.text = i.conversation ?? '';
        _outcomeId = i.outcomeId;
        _statusId = i.statusId;
        _nextAction.text = i.nextAction ?? '';
        _nextFollowUp = i.nextFollowUp;
        _handledBy.text = i.handledBy ?? '';
        for (final a in await repo.getVoiceNotes(i.id)) {
          _voiceNotes.add(VoiceNoteDraft(
              path: a.pathOrUrl, durationMs: a.durationMs, existingId: a.id));
        }
      }
    }
    for (final c in [_subject, _conversation, _nextAction, _handledBy]) {
      c.addListener(_markDirty);
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (widget.startRecording) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _record());
    }
  }

  void _markDirty() => _dirty = true;

  void _change(VoidCallback fn) {
    setState(() {
      fn();
      _dirty = true;
    });
  }

  @override
  void dispose() {
    _dictation
      ..removeListener(_onDictation)
      ..dispose();
    for (final c in [_subject, _conversation, _nextAction, _handledBy]) {
      c.dispose();
    }
    super.dispose();
  }

  // ---- Pickers -----------------------------------------------------------

  Future<void> _pickCustomer() async {
    final c = await showCustomerPicker(context);
    if (c != null) {
      _change(() {
        _customer = c;
        _customerError = false;
      });
    }
  }

  Future<void> _pickDate() async {
    final d = parseIsoDate(_occurredOn);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(d.year, d.month, d.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) _change(() => _occurredOn = isoDate(picked));
  }

  Future<void> _pickTime() async {
    final parts = (_occurredTime ?? nowTimeHm()).split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
          hour: int.tryParse(parts.first) ?? 9,
          minute: int.tryParse(parts.last) ?? 0),
    );
    if (picked != null) {
      _change(() => _occurredTime = normalizeTime('${picked.hour}:${picked.minute}'));
    }
  }

  Future<void> _pickNextFollowUp() async {
    final base = parseIsoDate(_nextFollowUp ?? todayIso());
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(base.year, base.month, base.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) _change(() => _nextFollowUp = isoDate(picked));
  }

  // ---- Voice -------------------------------------------------------------

  Future<void> _toggleDictation() async {
    if (_dictation.isListening) {
      await _dictation.stop();
    } else {
      FocusScope.of(context).unfocus();
      _dirty = true;
      await _dictation.start(_conversation, _dictationLocale);
    }
  }

  void _showDictationProblem(DictationProblem problem) {
    final l = AppLocalizations.of(context);
    _dictation.clearProblem();
    if (problem == DictationProblem.offlinePackMissing) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l.dictationOfflineTitle),
          content: Text(l.dictationOfflineBody),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(MaterialLocalizations.of(ctx).okButtonLabel),
            ),
          ],
        ),
      );
      return;
    }
    final text = switch (problem) {
      DictationProblem.unavailable => l.dictationUnavailable,
      DictationProblem.noSpeech => l.dictationNoSpeech,
      _ => l.dictationFailed,
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _record() async {
    if (_dictation.isListening) await _dictation.stop();
    if (!mounted) return;
    final note =
        await showVoiceRecorderSheet(context, ref.read(voiceStorageProvider));
    if (note != null) _change(() => _voiceNotes.add(note));
  }

  Future<void> _removeNote(VoiceNoteDraft note) async {
    final l = AppLocalizations.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l.deleteVoiceNoteTitle,
      body: l.deleteVoiceNoteBody,
      confirmLabel: l.delete,
      destructive: true,
    );
    if (!ok) return;
    if (note.isNew) {
      await ref.read(voiceStorageProvider).deleteUnsaved(note.path);
    }
    _change(() {
      _voiceNotes.remove(note);
      if (!note.isNew) _removedNoteIds.add(note.existingId!);
    });
  }

  // ---- Save / delete / leave ---------------------------------------------

  Future<void> _save() async {
    if (_saving) return;
    final customer = _customer;
    if (customer == null || _statusId == null) {
      setState(() => _customerError = customer == null);
      return;
    }
    if (_dictation.isListening) await _dictation.stop();
    setState(() => _saving = true);
    try {
      final draft = InteractionDraft(
        customerId: customer.id,
        occurredOn: _occurredOn,
        occurredTime: _occurredTime,
        contactTypeId: _typeId,
        subject: _subject.text,
        conversation: _conversation.text,
        outcomeId: _outcomeId,
        statusId: _statusId!,
        nextAction: _nextAction.text,
        nextFollowUp: _nextFollowUp,
        handledBy: _handledBy.text,
      );
      final repo = ref.read(interactionRepositoryProvider);
      if (_isNew) {
        await repo.create(draft, voiceNotes: _voiceNotes);
      } else {
        await repo.update(widget.interactionId!, draft,
            voiceNotes: _voiceNotes, removedAttachmentIds: _removedNoteIds);
      }
      _dirty = false;
      if (!mounted) return;
      context.pop(followUpSavedResult);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l.deleteFollowUpTitle,
      body: l.deleteFollowUpBody,
      confirmLabel: l.delete,
      destructive: true,
    );
    if (!ok) return;
    await ref.read(interactionRepositoryProvider).delete(widget.interactionId!);
    _dirty = false;
    if (!mounted) return;
    context.pop('$followUpDeletedPrefix${widget.interactionId}');
  }

  /// Back with unsaved changes: ask, and delete new recordings on discard.
  Future<void> _confirmLeave() async {
    final l = AppLocalizations.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l.discardChangesTitle,
      body: l.discardChangesBody,
      confirmLabel: l.discard,
      destructive: true,
    );
    if (!ok) return;
    await _dictation.stop();
    final storage = ref.read(voiceStorageProvider);
    for (final n in _voiceNotes.where((n) => n.isNew)) {
      await storage.deleteUnsaved(n.path);
    }
    _dirty = false;
    if (mounted) context.pop();
  }

  // ---- UI ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final types = ref.watch(lookupsProvider(LookupTypes.contactType)).value ??
        const <Lookup>[];
    final outcomes =
        ref.watch(lookupsProvider(LookupTypes.outcome)).value ?? const <Lookup>[];
    final statuses =
        ref.watch(lookupsProvider(LookupTypes.status)).value ?? const <Lookup>[];
    final storage = ref.watch(voiceStorageProvider);
    final today = todayIso();

    final title = _isNew
        ? l.newFollowUp
        : (_existing == null
            ? l.editFollowUp
            : l.editFollowUpNo(_existing!.logNo));

    Widget section(String text) => Padding(
          padding: const EdgeInsetsDirectional.only(
              top: Space.lg, bottom: Space.sm),
          child: Text(text, style: theme.textTheme.titleSmall),
        );

    return PopScope(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_saving) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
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
            : ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.lg, Space.sm, Space.lg, Space.xl),
                children: [
                  // Customer
                  InkWell(
                    borderRadius: Radii.controlAll,
                    onTap: _isNew ? _pickCustomer : null,
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: '${l.customer} *',
                        errorText: _customerError ? l.pickCustomerFirst : null,
                        prefixIcon: const Icon(Icons.person_outline),
                        suffixIcon:
                            _isNew ? const Icon(Icons.arrow_drop_down) : null,
                      ),
                      child: Text(
                        _customer == null
                            ? l.pickCustomer
                            : [
                                _customer!.name,
                                _customer!.code,
                                if (_customer!.phone != null)
                                  ltr(formatPhoneDisplay(_customer!.phone)),
                              ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  // Date + time
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: InkWell(
                          borderRadius: Radii.controlAll,
                          onTap: _pickDate,
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: l.contactDate,
                              suffixIcon: const Icon(Icons.calendar_today),
                            ),
                            child: Text(_occurredOn,
                                style: tabular(theme.textTheme.bodyLarge)),
                          ),
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        flex: 2,
                        child: InkWell(
                          borderRadius: Radii.controlAll,
                          onTap: _pickTime,
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: l.contactTime,
                              suffixIcon: const Icon(Icons.schedule),
                            ),
                            child: Text(_occurredTime ?? '–',
                                style: tabular(theme.textTheme.bodyLarge)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  section(l.contactType),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final t in types)
                        ChoiceChip(
                          label: Text(lookupLabel(context, t)),
                          selected: _typeId == t.id,
                          onSelected: (sel) =>
                              _change(() => _typeId = sel ? t.id : null),
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.lg),
                  TextField(
                    controller: _subject,
                    decoration: InputDecoration(labelText: l.subject),
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: Space.md),
                  TextField(
                    controller: _conversation,
                    decoration: InputDecoration(
                      labelText: l.conversation,
                      alignLabelWithHint: true,
                      helperText:
                          _dictation.isListening ? l.dictationListening : null,
                    ),
                    textCapitalization: TextCapitalization.sentences,
                    minLines: 3,
                    maxLines: 10,
                  ),
                  const SizedBox(height: Space.sm),
                  _DictationRow(
                    locales: _dictationLocales,
                    selected: _dictationLocale,
                    listening: _dictation.isListening,
                    onLocale: (v) => setState(() => _dictationLocale = v),
                    onToggle: _toggleDictation,
                  ),
                  section(l.voiceNotes),
                  for (var n = 0; n < _voiceNotes.length; n++)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(bottom: Space.sm),
                      child: VoiceNoteTile(
                        key: ValueKey(_voiceNotes[n].path),
                        relativePath: _voiceNotes[n].path,
                        durationMs: _voiceNotes[n].durationMs,
                        storage: storage,
                        index: n + 1,
                        onDelete: () => _removeNote(_voiceNotes[n]),
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: _record,
                    icon: const Icon(Icons.fiber_manual_record),
                    label: Text(l.recordVoiceNote),
                  ),
                  const SizedBox(height: Space.lg),
                  DropdownButtonFormField<String?>(
                    key: ValueKey('outcome-${outcomes.length}'),
                    initialValue: outcomes.any((o) => o.id == _outcomeId)
                        ? _outcomeId
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l.outcome),
                    items: [
                      DropdownMenuItem<String?>(value: null, child: Text(l.none)),
                      for (final o in outcomes)
                        DropdownMenuItem<String?>(
                            value: o.id, child: Text(lookupLabel(context, o))),
                    ],
                    onChanged: (v) => _change(() => _outcomeId = v),
                  ),
                  section(l.status),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final s in statuses)
                        ChoiceChip(
                          label: Text(lookupLabel(context, s)),
                          selected: _statusId == s.id,
                          onSelected: (sel) {
                            if (sel) _change(() => _statusId = s.id);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.lg),
                  TextField(
                    controller: _nextAction,
                    decoration: InputDecoration(labelText: l.nextAction),
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  const SizedBox(height: Space.md),
                  InkWell(
                    borderRadius: Radii.controlAll,
                    onTap: _pickNextFollowUp,
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: l.nextFollowUp,
                        prefixIcon: const Icon(Icons.event),
                        suffixIcon: _nextFollowUp == null
                            ? const Icon(Icons.calendar_today)
                            : IconButton(
                                tooltip: l.clear,
                                icon: const Icon(Icons.close),
                                onPressed: () =>
                                    _change(() => _nextFollowUp = null),
                              ),
                      ),
                      child: Text(_nextFollowUp ?? l.notSet,
                          style: tabular(theme.textTheme.bodyLarge)),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final s in FollowUpShortcut.values)
                        ChoiceChip(
                          label: Text(switch (s) {
                            FollowUpShortcut.plus1d => l.plusOneDay,
                            FollowUpShortcut.plus3d => l.plusThreeDays,
                            FollowUpShortcut.plus1w => l.plusOneWeek,
                          }),
                          selected:
                              _nextFollowUp == followUpShortcutDate(s, today),
                          onSelected: (_) => _change(() =>
                              _nextFollowUp = followUpShortcutDate(s, today)),
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.lg),
                  TextField(
                    controller: _handledBy,
                    decoration: InputDecoration(labelText: l.handledBy),
                    textCapitalization: TextCapitalization.words,
                  ),
                ],
              ),
        bottomNavigationBar: _loading
            ? null
            : SaveBar(
                label: l.save,
                saving: _saving,
                onPressed: _save,
              ),
      ),
    );
  }
}

/// AR / EN switch and the Dictate button under Conversation.
class _DictationRow extends StatelessWidget {
  const _DictationRow({
    required this.locales,
    required this.selected,
    required this.listening,
    required this.onLocale,
    required this.onToggle,
  });

  final List<String> locales;
  final String selected;
  final bool listening;
  final ValueChanged<String> onLocale;
  final VoidCallback onToggle;

  static String _short(String locale) =>
      locale.split(RegExp('[-_]')).first.toUpperCase();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final shown = locales.take(3).toList();
    return Row(
      children: [
        if (shown.length > 1)
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              for (final loc in shown)
                ButtonSegment(value: loc, label: Text(_short(loc))),
            ],
            selected: {shown.contains(selected) ? selected : shown.first},
            onSelectionChanged:
                listening ? null : (s) => onLocale(s.first),
          ),
        const SizedBox(width: Space.md),
        Expanded(
          child: FilledButton.tonalIcon(
            style: listening
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  )
                : null,
            onPressed: onToggle,
            icon: Icon(listening ? Icons.stop : Icons.mic),
            label: Text(
              listening ? l.dictationStop : l.dictate,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }
}
