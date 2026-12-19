import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Where the lock settings live: the phone's secure storage (Android
/// Keystore), not the database. So a restored backup never changes the PIN
/// of this phone, and the PIN is never inside a backup file.
abstract class LockStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureLockStore implements LockStore {
  const SecureLockStore([this._storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// In memory (tests).
class MemoryLockStore implements LockStore {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// Lock after the app was in the background this long. 0 = immediately.
const List<int> lockTimeoutChoices = [0, 1, 5, 15];

/// PINs are 4 to 6 digits.
bool isValidPin(String pin) => RegExp(r'^[0-9]{4,6}$').hasMatch(pin);

/// App lock: PIN plus fingerprint / face. Off by default.
class AppLock extends ChangeNotifier with WidgetsBindingObserver {
  AppLock({
    LockStore? store,
    Future<bool> Function(String reason)? biometricAuth,
    Future<bool> Function()? biometricAvailable,
    DateTime Function()? clock,
  }) : _store = store ?? const SecureLockStore(),
       _biometricAuth = biometricAuth ?? _deviceAuth,
       _biometricAvailable = biometricAvailable ?? _deviceCanAuth,
       _clock = clock ?? DateTime.now;

  static final AppLock instance = AppLock();

  static const _pinKey = 'salesup_lock_pin_v1';
  static const _timeoutKey = 'salesup_lock_timeout_v1';
  static const _biometricKey = 'salesup_lock_biometric_v1';

  /// Wrong PINs allowed before a short wait.
  static const maxTries = 5;
  static const waitAfterTries = Duration(seconds: 30);

  final LockStore _store;
  final Future<bool> Function(String reason) _biometricAuth;
  final Future<bool> Function() _biometricAvailable;
  final DateTime Function() _clock;

  bool _enabled = false;
  bool _biometric = true;
  int _timeoutMinutes = 1;
  int _pinLength = 4;
  bool _locked = false;
  bool _observing = false;
  DateTime? _backgroundSince;
  int _suppress = 0;
  int _wrongTries = 0;
  DateTime? _waitUntil;

  bool get enabled => _enabled;
  bool get biometric => _biometric;
  int get timeoutMinutes => _timeoutMinutes;

  /// Digits in the PIN (the lock screen checks once that many are typed).
  int get pinLength => _pinLength;
  bool get locked => _enabled && _locked;

  /// While set, a wrong-PIN wait is running.
  DateTime? get waitUntil =>
      (_waitUntil != null && _clock().isBefore(_waitUntil!))
      ? _waitUntil
      : null;

  static Future<bool> _deviceAuth(String reason) async {
    try {
      return await LocalAuthentication().authenticate(
        localizedReason: reason,
        biometricOnly: true,
      );
    } catch (e) {
      debugPrint('Biometric unlock failed: $e');
      return false;
    }
  }

  static Future<bool> _deviceCanAuth() async {
    try {
      final auth = LocalAuthentication();
      return await auth.isDeviceSupported() &&
          (await auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Reads the settings. At app start the app opens locked when the lock
  /// is on.
  Future<void> load() async {
    try {
      final pin = await _store.read(_pinKey);
      _enabled = pin != null && isValidPin(pin);
      if (_enabled) _pinLength = pin!.length;
      _timeoutMinutes = int.tryParse(await _store.read(_timeoutKey) ?? '') ?? 1;
      _biometric = (await _store.read(_biometricKey)) != 'false';
    } catch (e) {
      debugPrint('Lock settings unavailable: $e');
      _enabled = false;
    }
    _locked = _enabled;
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    notifyListeners();
  }

  Future<bool> canUseBiometric() => _biometricAvailable();

  /// Turns the lock on (or changes the PIN).
  Future<void> setPin(String pin) async {
    if (!isValidPin(pin)) throw ArgumentError('PIN must be 4 to 6 digits');
    await _store.write(_pinKey, pin);
    _pinLength = pin.length;
    _enabled = true;
    _locked = false;
    notifyListeners();
  }

  Future<void> disable() async {
    await _store.delete(_pinKey);
    _enabled = false;
    _locked = false;
    notifyListeners();
  }

  Future<void> setTimeout(int minutes) async {
    await _store.write(_timeoutKey, '$minutes');
    _timeoutMinutes = minutes;
    notifyListeners();
  }

  Future<void> setBiometric(bool on) async {
    await _store.write(_biometricKey, '$on');
    _biometric = on;
    notifyListeners();
  }

  /// True when [pin] is right; the app unlocks.
  Future<bool> unlockWithPin(String pin) async {
    if (waitUntil != null) return false;
    final stored = await _store.read(_pinKey);
    if (stored != null && stored == pin) {
      _wrongTries = 0;
      _locked = false;
      notifyListeners();
      return true;
    }
    _wrongTries++;
    if (_wrongTries >= maxTries) {
      _wrongTries = 0;
      _waitUntil = _clock().add(waitAfterTries);
    }
    notifyListeners();
    return false;
  }

  /// Checks [pin] without unlocking (to change or turn off the lock).
  Future<bool> checkPin(String pin) async =>
      (await _store.read(_pinKey)) == pin;

  Future<bool> unlockWithBiometric(String reason) async {
    if (!_enabled || !_biometric) return false;
    final ok = await suppressWhile(() => _biometricAuth(reason));
    if (ok) {
      _wrongTries = 0;
      _locked = false;
      notifyListeners();
    }
    return ok;
  }

  /// Runs [action] (share sheet, file picker, fingerprint prompt) without
  /// locking when the app comes back from it.
  Future<T> suppressWhile<T>(Future<T> Function() action) async {
    _suppress++;
    try {
      return await action();
    } finally {
      _suppress--;
      _backgroundSince = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        if (_suppress == 0) _backgroundSince ??= _clock();
      case AppLifecycleState.resumed:
        onResumed();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  /// Back in front: lock if it was away at least the chosen time.
  @visibleForTesting
  void onResumed() {
    final since = _backgroundSince;
    _backgroundSince = null;
    if (!_enabled || since == null || _suppress > 0) return;
    if (_clock().difference(since) >= Duration(minutes: _timeoutMinutes)) {
      _locked = true;
      notifyListeners();
    }
  }

  @visibleForTesting
  void wentToBackground() => _backgroundSince ??= _clock();
}
