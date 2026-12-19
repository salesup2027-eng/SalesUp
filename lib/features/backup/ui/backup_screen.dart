import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/dialogs.dart';
import '../../../core/reminders.dart';
import '../../../core/theme.dart';
import '../../../data/db/connection.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../lock/app_lock.dart';
import '../backup_reminder.dart';
import '../backup_service.dart';
import 'backup_banner.dart';

/// The backup password, if the user chose to keep it on this phone (secure
/// storage, never in the database or the backup).
class BackupPasswordStore {
  const BackupPasswordStore([this._storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage _storage;
  static const _key = 'salesup_backup_password_v1';

  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(String password) =>
      _storage.write(key: _key, value: password);
  Future<void> forget() => _storage.delete(key: _key);
}

final backupPasswordStoreProvider =
    Provider<BackupPasswordStore>((ref) => const BackupPasswordStore());

final savedBackupPasswordProvider = FutureProvider<bool>(
    (ref) async => (await ref.watch(backupPasswordStoreProvider).read()) != null);

Future<BackupService> _service() async {
  final support = await getApplicationSupportDirectory();
  final temp = await getTemporaryDirectory();
  final key = await DbKeyStore().read();
  if (key == null) throw StateError('Database key missing');
  return BackupService(
    supportDir: support.path,
    tempDir: p.join(temp.path, 'backups'),
    deviceHexKey: key,
    dbFileName: dbFileName,
  );
}

const _backupMime = 'application/octet-stream';

/// Settings › Backup: make a backup file, share or save it, restore one,
/// and the weekly reminder.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _busy = false;
  String? _busyText;
  File? _lastFile;

  Future<void> _run(String text, Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _busyText = text;
    });
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyText = null;
        });
      }
    }
  }

  String _errorText(AppLocalizations l, Object e) => switch (e) {
        BackupException(error: BackupError.wrongPasswordOrNotBackup) =>
          l.backupWrongPassword,
        BackupException(error: BackupError.notABackup) => l.backupNotABackup,
        BackupException(error: BackupError.newerVersion) =>
          l.backupNewerVersion,
        BackupException(error: BackupError.storageFull) => l.exportStorageFull,
        _ => l.backupFailed('$e'),
      };

  void _snack(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  /// Password for a new backup: the saved one, or asked (twice).
  Future<String?> _passwordForBackup() async {
    final store = ref.read(backupPasswordStoreProvider);
    final saved = await store.read();
    if (saved != null) return saved;
    if (!mounted) return null;
    final result = await showDialog<(String, bool)>(
      context: context,
      builder: (ctx) => const _PasswordDialog(confirm: true),
    );
    if (result == null) return null;
    if (result.$2) {
      await store.save(result.$1);
      ref.invalidate(savedBackupPasswordProvider);
    }
    return result.$1;
  }

  Future<void> _create() async {
    final l = AppLocalizations.of(context);
    final password = await _passwordForBackup();
    if (password == null || !mounted) return;
    await _run(l.backupWorking, () async {
      try {
        final db = ref.read(databaseProvider);
        final file = await (await _service()).create(db, password);
        await ref
            .read(settingsRepositoryProvider)
            .set(SettingKeys.lastBackupAt, DateTime.now().toUtc().toIso8601String());
        if (!mounted) return;
        setState(() => _lastFile = file);
        _snack(l.backupCreated);
        await _share(file);
      } catch (e) {
        if (mounted) _snack(_errorText(l, e));
      }
    });
  }

  Future<void> _share(File file) async {
    final l = AppLocalizations.of(context);
    final name = p.basename(file.path);
    await AppLock.instance.suppressWhile(() => SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: _backupMime, name: name)],
            fileNameOverrides: [name],
            subject: l.backupShareSubject,
          ),
        ));
  }

  Future<void> _saveToPhone(File file) async {
    final l = AppLocalizations.of(context);
    try {
      final bytes = await file.readAsBytes();
      final uri = await AppLock.instance.suppressWhile(() => FilePicker.saveFile(
            fileName: p.basename(file.path),
            bytes: bytes,
            mimeType: _backupMime,
            dialogTitle: l.saveToPhone,
          ));
      if (uri != null && mounted) _snack(l.backupSaved);
    } catch (e) {
      if (mounted) _snack(_errorText(l, e));
    }
  }

  Future<void> _restore() async {
    final l = AppLocalizations.of(context);
    final picked = await AppLock.instance
        .suppressWhile(() => FilePicker.pickFile(dialogTitle: l.chooseBackupFile));
    if (picked == null || !mounted) return;
    final service = await _service();
    // Copy the picked file (it may be a content:// document) to temp.
    final local = File(p.join(service.tempDir, 'picked_backup.salesup'));
    await Directory(service.tempDir).create(recursive: true);
    final sink = local.openWrite();
    try {
      await sink.addStream(picked.readAsByteStream());
    } finally {
      await sink.close();
    }
    if (!mounted) return;

    final saved = await ref.read(backupPasswordStoreProvider).read();
    String? password = saved;
    BackupInfo? info;
    while (info == null) {
      if (password == null) {
        if (!mounted) return;
        final r = await showDialog<(String, bool)>(
          context: context,
          builder: (ctx) => const _PasswordDialog(confirm: false),
        );
        if (r == null) return;
        password = r.$1;
      }
      try {
        info = await service.inspect(local, password,
            appSchema: ref.read(databaseProvider).schemaVersion);
      } on BackupException catch (e) {
        if (!mounted) return;
        _snack(_errorText(l, e));
        if (e.error != BackupError.wrongPasswordOrNotBackup) return;
        password = null;
      }
    }
    if (!mounted) return;
    final ok = await showConfirmDialog(
      context,
      title: l.restoreConfirmTitle,
      body: _summary(l, info),
      confirmLabel: l.restoreReplace,
      destructive: true,
    );
    if (!ok || !mounted) return;
    final host = ref.read(databaseHostProvider);
    final db = ref.read(databaseProvider);
    final pw = password!;
    await _run(l.restoreWorking, () async {
      try {
        await service.prepareRestore(db, local, pw);
        // The app starts over on the restored data; this screen is gone.
        await host.replaceDatabase(service.commitRestore);
      } catch (e) {
        await service.cancelRestore();
        if (mounted) _snack(_errorText(l, e));
      }
    });
  }

  String _summary(AppLocalizations l, BackupInfo info) {
    final f = DateFormat.yMMMd(l.localeName).add_jm();
    String date(String iso) {
      final d = DateTime.tryParse(iso);
      return d == null ? '' : f.format(d.toLocal());
    }

    return [
      l.restoreMadeOn(date(info.createdAt), info.appVersion),
      if (info.lastChange != null) l.restoreLastChange(date(info.lastChange!)),
      l.restoreCounts(info.customers, info.followUps, info.ledgerEntries,
          info.reminders, info.voiceNotes),
      '',
      l.restoreWarning,
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider).value;
    final repo = ref.read(settingsRepositoryProvider);
    final savedPassword = ref.watch(savedBackupPasswordProvider).value ?? false;
    final last = settings?.lastBackupAt;
    final days = daysSinceBackup(last, DateTime.now());
    final old = days == null || days >= backupWarnAfterDays;
    final dateFormat = DateFormat.yMMMEd(l.localeName).add_jm();
    final weekdays = DateFormat.EEEE(l.localeName);

    Future<void> reschedule() async =>
        scheduleBackupReminder(await repo.get());

    return Scaffold(
      appBar: AppBar(title: Text(l.backupAndRestore)),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: [
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.backup_outlined,
                            color: old ? Brand.amberText : theme.colorScheme.primary),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: Text(
                            last == null
                                ? l.noBackupYet
                                : l.lastBackupOn(dateFormat.format(last.toLocal())),
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.sm),
                    Text(l.backupHelp, style: theme.textTheme.bodyMedium),
                    const SizedBox(height: Space.lg),
                    if (_busy)
                      Row(
                        children: [
                          const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 3)),
                          const SizedBox(width: Space.md),
                          Expanded(child: Text(_busyText ?? '')),
                        ],
                      )
                    else
                      SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          onPressed: _create,
                          icon: const Icon(Icons.backup),
                          label: Text(l.createBackupNow),
                        ),
                      ),
                    if (_lastFile != null && !_busy) ...[
                      const SizedBox(height: Space.sm),
                      Text(p.basename(_lastFile!.path),
                          style: theme.textTheme.bodySmall),
                      const SizedBox(height: Space.sm),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _share(_lastFile!),
                              icon: const Icon(Icons.ios_share),
                              label: Text(l.shareBackup),
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _saveToPhone(_lastFile!),
                              icon: const Icon(Icons.save_alt),
                              label: Text(l.saveToPhone),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: Space.lg),
            OutlinedButton.icon(
              onPressed: _busy ? null : _restore,
              icon: const Icon(Icons.settings_backup_restore),
              label: Text(l.restoreFromBackup),
            ),
            const SizedBox(height: Space.xl),
            Text(l.backupPassword, style: theme.textTheme.titleSmall),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.key_outlined),
              title: Text(savedPassword
                  ? l.backupPasswordSaved
                  : l.backupPasswordNotSaved),
              subtitle: Text(l.backupPasswordHelp),
              trailing: savedPassword
                  ? TextButton(
                      onPressed: () async {
                        await ref.read(backupPasswordStoreProvider).forget();
                        ref.invalidate(savedBackupPasswordProvider);
                      },
                      child: Text(l.forgetPassword),
                    )
                  : null,
            ),
            const SizedBox(height: Space.lg),
            Text(l.backupReminder, style: theme.textTheme.titleSmall),
            if (settings != null) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.notifications_active_outlined),
                title: Text(l.weeklyBackupReminder),
                value: settings.backupReminderEnabled,
                onChanged: (v) async {
                  await repo.set(SettingKeys.backupReminderEnabled, '$v');
                  await reschedule();
                },
              ),
              if (settings.backupReminderEnabled)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_repeat_outlined),
                  title: Text(l.backupReminderWhen),
                  subtitle: Text(
                      '${weekdays.format(DateTime.utc(2024, 1, settings.backupReminderDay))} · ${settings.backupReminderTime}'),
                  onTap: () async {
                    final day = await showModalBottomSheet<int>(
                      context: context,
                      builder: (ctx) => SafeArea(
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (final d in const [6, 7, 1, 2, 3, 4, 5])
                              ListTile(
                                title: Text(
                                    weekdays.format(DateTime.utc(2024, 1, d))),
                                selected: d == settings.backupReminderDay,
                                onTap: () => Navigator.of(ctx).pop(d),
                              ),
                          ],
                        ),
                      ),
                    );
                    if (day == null || !context.mounted) return;
                    final (h, m) = parseHhmm(settings.backupReminderTime);
                    final t = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay(hour: h, minute: m));
                    await repo.set(SettingKeys.backupReminderDay, '$day');
                    if (t != null) {
                      await repo.set(SettingKeys.backupReminderTime,
                          formatHhmm(t.hour, t.minute));
                    }
                    await reschedule();
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Backup password: typed once (restore) or twice (new backup), with
/// "Remember on this phone".
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.confirm});

  final bool confirm;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _first = TextEditingController();
  final _second = TextEditingController();
  bool _remember = true;
  bool _show = false;
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  void _submit() {
    final l = AppLocalizations.of(context);
    final pw = _first.text;
    if (widget.confirm && pw.length < 6) {
      setState(() => _error = l.backupPasswordTooShort);
      return;
    }
    if (pw.isEmpty) return;
    if (widget.confirm && pw != _second.text) {
      setState(() => _error = l.passwordsDoNotMatch);
      return;
    }
    Navigator.of(context).pop((pw, _remember));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final m = MaterialLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.confirm ? l.setBackupPassword : l.enterBackupPassword),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.confirm) ...[
              Text(l.backupPasswordWarning),
              const SizedBox(height: Space.md),
            ],
            TextField(
              controller: _first,
              autofocus: true,
              obscureText: !_show,
              decoration: InputDecoration(
                labelText: l.backupPassword,
                errorText: widget.confirm ? null : _error,
                suffixIcon: IconButton(
                  tooltip: _show ? l.hidePassword : l.showPassword,
                  icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _show = !_show),
                ),
              ),
              onSubmitted: (_) => widget.confirm ? null : _submit(),
            ),
            if (widget.confirm) ...[
              const SizedBox(height: Space.md),
              TextField(
                controller: _second,
                obscureText: !_show,
                decoration: InputDecoration(
                  labelText: l.repeatPassword,
                  errorText: _error,
                ),
                onSubmitted: (_) => _submit(),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _remember,
                onChanged: (v) => setState(() => _remember = v ?? true),
                title: Text(l.rememberPassword),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(m.cancelButtonLabel),
        ),
        FilledButton(onPressed: _submit, child: Text(m.okButtonLabel)),
      ],
    );
  }
}
