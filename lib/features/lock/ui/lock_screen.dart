import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/brand_mark.dart';
import '../../../core/theme.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../app_lock.dart';

/// Covers the app with the lock screen while [AppLock] is locked. The app
/// underneath keeps its place (open screen, typed text).
class AppLockGate extends StatelessWidget {
  const AppLockGate({super.key, required this.child, this.lock});

  final Widget child;

  /// Defaults to [AppLock.instance].
  final AppLock? lock;

  @override
  Widget build(BuildContext context) {
    final appLock = lock ?? AppLock.instance;
    return ListenableBuilder(
      listenable: appLock,
      builder: (context, _) => Stack(
        children: [
          // Hidden from screen readers and taps while locked.
          ExcludeSemantics(
            excluding: appLock.locked,
            child: IgnorePointer(ignoring: appLock.locked, child: child),
          ),
          if (appLock.locked) Positioned.fill(child: LockScreen(lock: appLock)),
        ],
      ),
    );
  }
}

/// PIN keypad, plus fingerprint / face when it is on.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.lock, this.title, this.onPin});

  final AppLock lock;

  /// Custom title (e.g. "Enter your current PIN").
  final String? title;

  /// When set, the keypad only collects a PIN and passes it here (used to
  /// set or check a PIN), instead of unlocking the app.
  final ValueChanged<String>? onPin;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _entered = '';
  bool _wrong = false;
  bool _showForgot = false;
  Timer? _tick;

  bool get _unlockMode => widget.onPin == null;

  @override
  void initState() {
    super.initState();
    if (_unlockMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _biometric());
    }
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.lock.waitUntil != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _biometric() async {
    if (!widget.lock.biometric || !await widget.lock.canUseBiometric()) return;
    if (!mounted) return;
    await widget.lock.unlockWithBiometric(
      AppLocalizations.of(context).unlockReason,
    );
  }

  int get _length => _unlockMode ? widget.lock.pinLength : 6;

  Future<void> _digit(String d) async {
    if (widget.lock.waitUntil != null || _entered.length >= _length) return;
    setState(() {
      _entered += d;
      _wrong = false;
    });
    if (_unlockMode && _entered.length == _length) {
      final ok = await widget.lock.unlockWithPin(_entered);
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _wrong = true;
          _entered = '';
        });
      }
    }
  }

  void _backspace() {
    if (_entered.isEmpty) return;
    setState(() => _entered = _entered.substring(0, _entered.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final wait = widget.lock.waitUntil;
    final seconds = wait == null
        ? 0
        : wait.difference(DateTime.now()).inSeconds + 1;
    final message = wait != null
        ? l.pinWait(seconds)
        : _wrong
        ? l.wrongPin
        : (widget.title ?? l.enterPin);

    Widget key(
      String label, {
      VoidCallback? onTap,
      Widget? icon,
      String? tooltip,
    }) => SizedBox(
      width: 76,
      height: 64,
      // No tooltips: the lock screen sits above the app's Navigator and
      // Overlay, where tooltips and dialogs cannot open.
      child: icon != null
          ? Semantics(
              button: true,
              label: tooltip,
              child: InkResponse(
                onTap: onTap,
                radius: 32,
                child: Center(
                  child: IconTheme.merge(
                    data: const IconThemeData(size: 28),
                    child: icon,
                  ),
                ),
              ),
            )
          : TextButton(
              onPressed: onTap,
              style: TextButton.styleFrom(
                shape: const CircleBorder(),
                textStyle: theme.textTheme.headlineSmall,
              ),
              child: Text(label),
            ),
    );

    final rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
    ];
    final showFingerprint = _unlockMode && widget.lock.biometric;
    final canSubmit = !_unlockMode && isValidPin(_entered);

    return Material(
      color: scheme.surface,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SalesUpMark(size: 56),
                const SizedBox(height: Space.lg),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: (_wrong || wait != null) ? scheme.error : null,
                  ),
                ),
                const SizedBox(height: Space.lg),
                Semantics(
                  label: l.pinDigitsEntered(_entered.length),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < _length; i++)
                        Container(
                          width: 14,
                          height: 14,
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i < _entered.length
                                ? scheme.primary
                                : Colors.transparent,
                            border: Border.all(color: scheme.primary, width: 2),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: Space.xl),
                // Keypad stays left-to-right in Arabic too, like a phone.
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Column(
                    children: [
                      for (final r in rows)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final d in r) key(d, onTap: () => _digit(d)),
                          ],
                        ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showFingerprint)
                            key(
                              '',
                              icon: const Icon(Icons.fingerprint),
                              tooltip: l.useFingerprint,
                              onTap: _biometric,
                            )
                          else if (canSubmit)
                            key(
                              '',
                              icon: Icon(
                                Icons.check_circle,
                                color: scheme.primary,
                              ),
                              tooltip: l.save,
                              onTap: () => widget.onPin!(_entered),
                            )
                          else
                            const SizedBox(width: 76, height: 64),
                          key('0', onTap: () => _digit('0')),
                          key(
                            '',
                            icon: const Icon(Icons.backspace_outlined),
                            tooltip: l.deleteDigit,
                            onTap: _backspace,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (_unlockMode) ...[
                  const SizedBox(height: Space.md),
                  TextButton(
                    onPressed: () => setState(() => _showForgot = !_showForgot),
                    child: Text(l.forgotPin),
                  ),
                  if (_showForgot)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: Text(
                        l.forgotPinBody,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
