import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/followup.dart';

/// Why dictation stopped with a message for the user.
enum DictationProblem {
  /// No speech service, or the microphone permission was refused.
  unavailable,

  /// Offline and the on-device language pack is not installed.
  offlinePackMissing,

  /// Nothing was recognised.
  noSpeech,

  /// Any other recogniser error.
  failed,
}

/// Dictation into a text field (a rough draft; the voice note is the
/// permanent record). Prefers on-device recognition and falls back to the
/// online recogniser once if the on-device language is not available.
class DictationController extends ChangeNotifier {
  DictationController({SpeechToText? speech}) : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;
  bool _initialised = false;
  bool _available = false;
  bool _preferOnDevice = true;
  bool _onDevice = true;
  bool _retried = false;
  bool _listening = false;
  bool _disposed = false;
  DictationProblem? _problem;

  TextEditingController? _target;
  String _base = '';
  String _localeId = 'ar-SA';

  bool get isListening => _listening;
  DictationProblem? get problem => _problem;

  /// Phone speech languages (for Settings). Empty when speech is unavailable.
  Future<List<LocaleName>> phoneLocales() async {
    if (!await _init()) return const [];
    return _speech.locales();
  }

  Future<bool> _init() async {
    if (_initialised) return _available;
    _initialised = true;
    try {
      _available = await _speech.initialize(
        onError: _onError,
        onStatus: _onStatus,
        options: [SpeechToText.androidNoBluetooth],
      );
    } catch (_) {
      _available = false;
    }
    return _available;
  }

  void clearProblem() {
    if (_problem == null) return;
    _problem = null;
    _notify();
  }

  /// Starts dictating into [target] in [localeId] (e.g. `ar-SA`). The words
  /// are appended after the text already in the field.
  Future<void> start(TextEditingController target, String localeId) async {
    _problem = null;
    _target = target;
    _localeId = localeId;
    _base = target.text;
    _retried = false;
    _onDevice = _preferOnDevice;
    if (!await _init()) {
      _problem = DictationProblem.unavailable;
      _notify();
      return;
    }
    await _listen();
  }

  Future<void> _listen() async {
    _listening = true;
    _notify();
    try {
      await _speech.listen(
        onResult: _onResult,
        listenOptions: SpeechListenOptions(
          localeId: _localeId,
          onDevice: _onDevice,
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
          listenFor: const Duration(minutes: 2),
          pauseFor: const Duration(seconds: 6),
        ),
      );
    } catch (_) {
      _listening = false;
      _problem = DictationProblem.failed;
      _notify();
    }
  }

  void _onResult(SpeechRecognitionResult r) {
    final target = _target;
    if (target == null) return;
    final text = appendDictation(_base, r.recognizedWords);
    target.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    if (r.finalResult) _base = text;
  }

  void _onStatus(String status) {
    if (status == SpeechToText.doneStatus ||
        status == SpeechToText.notListeningStatus) {
      if (_listening) {
        _listening = false;
        _notify();
      }
    } else if (status == SpeechToText.listeningStatus && !_listening) {
      _listening = true;
      _notify();
    }
  }

  void _onError(SpeechRecognitionError e) {
    final msg = e.errorMsg;
    final languageMissing = msg == 'error_language_not_supported' ||
        msg == 'error_language_unavailable';
    final network = msg == 'error_network' ||
        msg == 'error_network_timeout' ||
        msg == 'error_server' ||
        msg == 'error_server_disconnected';

    if (_onDevice && !_retried && (languageMissing || msg == 'error_client')) {
      // No on-device model for this language: try the online recogniser.
      _retried = true;
      _onDevice = false;
      _preferOnDevice = false;
      Future<void>.delayed(const Duration(milliseconds: 300), () {
        if (!_disposed) _listen();
      });
      return;
    }
    if (!e.permanent) return;
    _listening = false;
    _problem = switch (msg) {
      _ when network || languageMissing => DictationProblem.offlinePackMissing,
      'error_no_match' || 'error_speech_timeout' => DictationProblem.noSpeech,
      'error_permission' => DictationProblem.unavailable,
      _ => DictationProblem.failed,
    };
    _notify();
  }

  Future<void> stop() async {
    if (!_listening) return;
    await _speech.stop();
    _listening = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_listening) _speech.cancel();
    super.dispose();
  }
}
