import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../app_lock.dart';
import 'lock_screen.dart';

/// Settings › App lock: on/off with a PIN, change PIN, fingerprint / face,
/// and how soon the app locks in the background.
class LockSettingsScreen extends StatefulWidget {
  const LockSettingsScreen({super.key, this.lock});

  /// Defaults to [AppLock.instance].
  final AppLock? lock;

  @override
  State<LockSettingsScreen> createState() => _LockSettingsScreenState();
}

class _LockSettingsScreenState extends State<LockSettingsScreen> {
  bool _biometricAvailable = false;

  AppLock get _lock => widget.lock ?? AppLock.instance;

  @override
  void initState() {
    super.initState();
    _lock.canUseBiometric().then((v) {
      if (mounted) setState(() => _biometricAvailable = v);
    });
  }

  /// Shows the keypad and returns the PIN typed, or null.
  Future<String?> _askPin(String title) => Navigator.of(context).push<String>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (ctx) => Scaffold(
            appBar: AppBar(),
            body: LockScreen(
              lock: _lock,
              title: title,
              onPin: (pin) => Navigator.of(ctx).pop(pin),
            ),
          ),
        ),
      );

  /// New PIN typed twice. Null when cancelled or the two differ.
  Future<String?> _newPin() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final first = await _askPin(l.chooseNewPin);
    if (first == null || !mounted) return null;
    final second = await _askPin(l.confirmNewPin);
    if (second == null) return null;
    if (first != second) {
      messenger.showSnackBar(SnackBar(content: Text(l.pinsDoNotMatch)));
      return null;
    }
    return first;
  }

  Future<bool> _checkCurrent() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final pin = await _askPin(l.enterCurrentPin);
    if (pin == null) return false;
    final ok = await _lock.checkPin(pin);
    if (!ok) messenger.showSnackBar(SnackBar(content: Text(l.wrongPin)));
    return ok;
  }

  Future<void> _toggle(bool on) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (on) {
      final pin = await _newPin();
      if (pin == null) return;
      await _lock.setPin(pin);
      messenger.showSnackBar(SnackBar(content: Text(l.lockTurnedOn)));
    } else {
      if (!await _checkCurrent()) return;
      await _lock.disable();
      messenger.showSnackBar(SnackBar(content: Text(l.lockTurnedOff)));
    }
    if (mounted) setState(() {});
  }

  Future<void> _changePin() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!await _checkCurrent()) return;
    final pin = await _newPin();
    if (pin == null) return;
    await _lock.setPin(pin);
    messenger.showSnackBar(SnackBar(content: Text(l.pinChanged)));
  }

  String _timeoutLabel(AppLocalizations l, int m) =>
      m == 0 ? l.lockImmediately : l.lockAfterMinutes(m);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.appLock)),
      body: ListenableBuilder(
        listenable: _lock,
        builder: (context, _) => ListView(
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.lock_outline),
              title: Text(l.appLock),
              subtitle: Text(l.appLockSub),
              value: _lock.enabled,
              onChanged: _toggle,
            ),
            if (_lock.enabled) ...[
              ListTile(
                leading: const Icon(Icons.pin_outlined),
                title: Text(l.changePin),
                trailing: const Icon(Icons.chevron_right),
                onTap: _changePin,
              ),
              SwitchListTile(
                secondary: const Icon(Icons.fingerprint),
                title: Text(l.useFingerprint),
                subtitle: Text(_biometricAvailable
                    ? l.useFingerprintSub
                    : l.fingerprintNotAvailable),
                value: _lock.biometric && _biometricAvailable,
                onChanged: _biometricAvailable ? _lock.setBiometric : null,
              ),
              ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: Text(l.lockAfter),
                trailing: DropdownButton<int>(
                  value: lockTimeoutChoices.contains(_lock.timeoutMinutes)
                      ? _lock.timeoutMinutes
                      : 1,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final m in lockTimeoutChoices)
                      DropdownMenuItem(
                          value: m, child: Text(_timeoutLabel(l, m))),
                  ],
                  onChanged: (v) {
                    if (v != null) _lock.setTimeout(v);
                  },
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Text(l.appLockNote, style: theme.textTheme.bodySmall),
            ),
          ],
        ),
      ),
    );
  }
}
