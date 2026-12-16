import 'dart:async';

import 'package:flutter/material.dart';
import 'package:record/record.dart';

import '../../../core/followup.dart';
import '../../../core/theme.dart';
import '../../../data/daos/interactions_dao.dart';
import '../../../l10n/gen/app_localizations.dart';
import 'voice_storage.dart';

/// AAC-LC mono at 64 kbps: clear speech, about 0.5 MB per minute.
const voiceNoteConfig = RecordConfig(
  encoder: AudioEncoder.aacLc,
  bitRate: 64000,
  sampleRate: 44100,
  numChannels: 1,
);

/// Opens the recorder; recording starts at once. Returns the new note, or
/// null when the user cancels (the file is then deleted).
Future<VoiceNoteDraft?> showVoiceRecorderSheet(
    BuildContext context, VoiceStorage storage) {
  return showModalBottomSheet<VoiceNoteDraft>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    builder: (ctx) => VoiceRecorderSheet(storage: storage),
  );
}

enum _RecState { starting, recording, paused, saving, failed }

class VoiceRecorderSheet extends StatefulWidget {
  const VoiceRecorderSheet({super.key, required this.storage});

  final VoiceStorage storage;

  @override
  State<VoiceRecorderSheet> createState() => _VoiceRecorderSheetState();
}

class _VoiceRecorderSheetState extends State<VoiceRecorderSheet> {
  final _recorder = AudioRecorder();
  final _watch = Stopwatch();
  Timer? _ticker;
  String? _relative;
  _RecState _state = _RecState.starting;
  bool _permissionDenied = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final ok = await _recorder.hasPermission();
      if (!ok) {
        if (mounted) {
          setState(() {
            _permissionDenied = true;
            _state = _RecState.failed;
          });
        }
        return;
      }
      final rel = await widget.storage.newRelativePath();
      _relative = rel;
      await _recorder.start(voiceNoteConfig,
          path: await widget.storage.absolute(rel));
      _watch.start();
      _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (mounted) setState(() {});
      });
      if (mounted) setState(() => _state = _RecState.recording);
    } catch (_) {
      if (mounted) setState(() => _state = _RecState.failed);
    }
  }

  Future<void> _togglePause() async {
    if (_state == _RecState.recording) {
      await _recorder.pause();
      _watch.stop();
      setState(() => _state = _RecState.paused);
    } else if (_state == _RecState.paused) {
      await _recorder.resume();
      _watch.start();
      setState(() => _state = _RecState.recording);
    }
  }

  Future<void> _stopAndSave() async {
    if (_relative == null) return;
    setState(() => _state = _RecState.saving);
    _watch.stop();
    _ticker?.cancel();
    await _recorder.stop();
    _done = true;
    if (!mounted) return;
    Navigator.of(context).pop(VoiceNoteDraft(
      path: _relative!,
      durationMs: _watch.elapsedMilliseconds,
    ));
  }

  Future<void> _cancel() async {
    _done = true;
    _watch.stop();
    _ticker?.cancel();
    final rel = _relative;
    try {
      await _recorder.cancel();
    } catch (_) {
      // Nothing was recording.
    }
    if (rel != null) await widget.storage.deleteUnsaved(rel);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    final rel = _relative;
    if (!_done) {
      // Closed without Save or Cancel (e.g. the app was closed): drop it.
      _recorder.cancel().catchError((_) {}).whenComplete(() {
        if (rel != null) widget.storage.deleteUnsaved(rel);
      });
    }
    _recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final recording = _state == _RecState.recording;
    final paused = _state == _RecState.paused;
    final canSave = recording || paused;

    final status = switch (_state) {
      _RecState.starting => l.voiceStarting,
      _RecState.recording => l.voiceRecording,
      _RecState.paused => l.voicePaused,
      _RecState.saving => l.voiceSaving,
      _RecState.failed =>
        _permissionDenied ? l.micPermissionDenied : l.voiceFailed,
    };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _cancel();
      },
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
              Space.lg, 0, Space.lg, Space.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.voiceNote, style: theme.textTheme.titleLarge),
              const SizedBox(height: Space.lg),
              Row(
                children: [
                  Icon(
                    recording ? Icons.fiber_manual_record : Icons.mic_none,
                    color: recording ? scheme.error : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Text(status, style: theme.textTheme.bodyLarge),
                  ),
                  Text(
                    formatDuration(_watch.elapsed),
                    style: tabular(theme.textTheme.headlineSmall),
                  ),
                ],
              ),
              const SizedBox(height: Space.xl),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _state == _RecState.saving ? null : _cancel,
                      child: Text(l.cancel),
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: canSave ? _togglePause : null,
                      icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                      label: Text(paused ? l.voiceResume : l.voicePause),
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: canSave ? _stopAndSave : null,
                      icon: const Icon(Icons.stop),
                      label: Text(l.voiceStop),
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
