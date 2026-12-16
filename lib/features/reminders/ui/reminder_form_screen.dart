import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/clock.dart';
import '../../../core/dialogs.dart';
import '../../../core/reminders.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/reminders_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../followups/ui/customer_picker_sheet.dart';
import '../notifications/reminder_notifications.dart';
import '../notifications/reminder_text.dart';
import 'reminder_actions.dart';
import 'reminder_tile.dart' show reminderKindIcon;

/// Result returned when a reminder was saved.
const reminderSavedResult = 'reminder_saved';

/// New / edit reminder: meeting, payment due or follow-up call.
class ReminderFormScreen extends ConsumerStatefulWidget {
  const ReminderFormScreen({
    super.key,
    this.reminderId,
    this.customerId,
    this.kindCode,
  });

  final String? reminderId;
  final String? customerId;
  final String? kindCode;

  @override
  ConsumerState<ReminderFormScreen> createState() => _ReminderFormScreenState();
}

class _ReminderFormScreenState extends ConsumerState<ReminderFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _location = TextEditingController();
  final _amount = TextEditingController();
  final _notes = TextEditingController();

  ReminderKind _kind = ReminderKind.meeting;
  Customer? _customer;
  String _date = todayIso();
  String _time = '09:00';
  String _currency = 'SDG';
  RepeatRule _repeat = RepeatRule.none;
  Set<int> _alerts = defaultAlerts.toSet();
  ReminderListItem? _existing;
  bool _loading = true;
  bool _saving = false;

  bool get _isNew => widget.reminderId == null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await ref.read(settingsRepositoryProvider).get();
    _currency = settings.defaultCurrency;
    if (_isNew) {
      _kind = ReminderKind.values.firstWhere(
        (k) => k.code == widget.kindCode,
        orElse: () => ReminderKind.meeting,
      );
      final now = wallClockNow();
      _date = isoDate(now.add(const Duration(days: 1)));
      _time = settings.reminderTime;
      if (widget.customerId != null) {
        _customer = await ref
            .read(customerRepositoryProvider)
            .getById(widget.customerId!);
      }
    } else {
      final item = await ref
          .read(reminderRepositoryProvider)
          .getItem(widget.reminderId!);
      if (item != null) {
        final r = item.reminder;
        _existing = item;
        _kind = item.kind;
        _date = r.dueDate;
        _time = r.dueTime;
        _title.text = r.title ?? '';
        _location.text = r.location ?? '';
        _amount.text = r.amount == null
            ? ''
            : NumberFormat('#,##0.##', 'en').format(r.amount);
        _currency = r.currency ?? _currency;
        _notes.text = r.notes ?? '';
        _repeat = RepeatRule.fromCode(r.repeat);
        _alerts = parseAlerts(r.alerts).toSet();
        if (r.customerId != null) {
          _customer = await ref
              .read(customerRepositoryProvider)
              .getById(r.customerId!);
        }
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in [_title, _location, _amount, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickCustomer() async {
    final c = await showCustomerPicker(context);
    if (c != null) setState(() => _customer = c);
  }

  Future<void> _pickDate() async {
    final d = parseIsoDate(_date);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(d.year, d.month, d.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = isoDate(picked));
  }

  Future<void> _pickTime() async {
    final (h, m) = parseHhmm(_time);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: h, minute: m),
    );
    if (picked != null) {
      setState(() => _time = formatHhmm(picked.hour, picked.minute));
    }
  }

  /// Android 13+ asks once for permission to show notifications.
  Future<void> _askNotificationsOnce() async {
    final settings = await ref.read(settingsRepositoryProvider).get();
    if (settings.notificationsAsked) return;
    await ref
        .read(settingsRepositoryProvider)
        .set(SettingKeys.notificationsAsked, 'true');
    await NotificationService.instance.requestPermission();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (_customer == null && _title.text.trim().isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(l.reminderNeedsCustomer)));
      return;
    }
    setState(() => _saving = true);
    try {
      final draft = ReminderDraft(
        kind: _kind,
        dueDate: _date,
        dueTime: _time,
        customerId: _customer?.id,
        title: _title.text,
        location: _location.text,
        amount: parseAmount(_amount.text),
        currency: _currency,
        notes: _notes.text,
        repeat: _repeat,
        alerts: _alerts.toList(),
      );
      await _askNotificationsOnce();
      final repo = ref.read(reminderRepositoryProvider);
      if (_isNew) {
        await repo.create(draft);
      } else {
        await repo.update(widget.reminderId!, draft);
      }
      if (!mounted) return;
      context.pop(reminderSavedResult);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l.deleteReminderTitle,
      body: l.deleteReminderBody,
      confirmLabel: l.delete,
      destructive: true,
    );
    if (!ok || !mounted) return;
    await deleteReminder(context, ref, _existing!);
    if (mounted) context.pop();
  }

  Future<void> _done() async {
    await markReminderDone(context, ref, _existing!);
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final settings = ref.watch(settingsProvider).value;
    final warning = dayWarning(
      _date,
      workingDays: settings?.workingDays ?? const {6, 7, 1, 2, 3, 4},
    );
    final isDone = _existing?.isDone ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? l.newReminder : l.editReminder),
        actions: [
          if (_existing != null && !isDone)
            IconButton(
              tooltip: l.markDone,
              icon: const Icon(Icons.check_circle_outline),
              onPressed: _done,
            ),
          if (_existing != null)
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
                  if (isDone)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.md),
                      child: Text(
                        l.reminderIsDone,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  SegmentedButton<ReminderKind>(
                    showSelectedIcon: false,
                    segments: [
                      for (final k in ReminderKind.values)
                        ButtonSegment(
                          value: k,
                          icon: Icon(reminderKindIcon(k)),
                          label: Text(
                            reminderKindShort(l, k),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    selected: {_kind},
                    onSelectionChanged: (v) => setState(() => _kind = v.first),
                  ),
                  const SizedBox(height: Space.lg),
                  InkWell(
                    onTap: _pickCustomer,
                    borderRadius: Radii.controlAll,
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: l.customer,
                        prefixIcon: const Icon(Icons.person_outline),
                        suffixIcon: _customer == null
                            ? const Icon(Icons.search)
                            : IconButton(
                                tooltip: l.clear,
                                icon: const Icon(Icons.clear),
                                onPressed: () =>
                                    setState(() => _customer = null),
                              ),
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
                  const SizedBox(height: Space.md),
                  TextFormField(
                    controller: _title,
                    decoration: InputDecoration(labelText: l.subject),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: Space.md),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: _pickDate,
                          borderRadius: Radii.controlAll,
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: l.date,
                              suffixIcon: const Icon(Icons.calendar_today),
                            ),
                            child: Text(
                              DateFormat.yMMMEd(
                                locale,
                              ).format(parseIsoDate(_date)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      SizedBox(
                        width: 120,
                        child: InkWell(
                          onTap: _pickTime,
                          borderRadius: Radii.controlAll,
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: l.time,
                              suffixIcon: const Icon(Icons.schedule),
                            ),
                            child: Text(ltr(_time)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (warning != DayWarning.none) ...[
                    const SizedBox(height: Space.sm),
                    _WarningBanner(
                      text: warning == DayWarning.holiday
                          ? l.holidayWarning
                          : l.dayOffWarning(
                              DateFormat.EEEE(
                                locale,
                              ).format(parseIsoDate(_date)),
                            ),
                    ),
                  ],
                  if (_kind == ReminderKind.meeting) ...[
                    const SizedBox(height: Space.md),
                    TextFormField(
                      controller: _location,
                      decoration: InputDecoration(
                        labelText: l.location,
                        prefixIcon: const Icon(Icons.place_outlined),
                      ),
                      textInputAction: TextInputAction.next,
                    ),
                  ],
                  if (_kind == ReminderKind.payment) ...[
                    const SizedBox(height: Space.md),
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
                              decimal: true,
                            ),
                            validator: (v) {
                              final a = parseAmount(v);
                              if (a == null) return l.requiredField;
                              if (a.isNaN) return l.invalidAmount;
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
                  ],
                  const SizedBox(height: Space.md),
                  DropdownButtonFormField<RepeatRule>(
                    isExpanded: true,
                    initialValue: _repeat,
                    decoration: InputDecoration(
                      labelText: l.repeat,
                      prefixIcon: const Icon(Icons.repeat),
                    ),
                    items: [
                      for (final r in RepeatRule.values)
                        DropdownMenuItem(
                          value: r,
                          child: Text(repeatLabel(l, r)),
                        ),
                    ],
                    onChanged: (v) =>
                        setState(() => _repeat = v ?? RepeatRule.none),
                  ),
                  const SizedBox(height: Space.lg),
                  Text(l.alertBefore, style: theme.textTheme.titleSmall),
                  const SizedBox(height: Space.sm),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final a in alertChoices)
                        FilterChip(
                          label: Text(alertLabel(l, a)),
                          selected: _alerts.contains(a),
                          onSelected: (on) => setState(() {
                            _alerts = {..._alerts};
                            on ? _alerts.add(a) : _alerts.remove(a);
                          }),
                        ),
                    ],
                  ),
                  if (_alerts.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.sm),
                      child: Text(
                        l.noAlertsHint,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  const SizedBox(height: Space.lg),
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
          : SaveBar(label: l.save, saving: _saving, onPressed: _save),
    );
  }
}

String reminderKindShort(AppLocalizations l, ReminderKind k) => switch (k) {
  ReminderKind.meeting => l.kindMeetingShort,
  ReminderKind.payment => l.kindPaymentShort,
  ReminderKind.call => l.kindCallShort,
};

class _WarningBanner extends StatelessWidget {
  const _WarningBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: dangerTint(theme.colorScheme),
        borderRadius: Radii.controlAll,
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
