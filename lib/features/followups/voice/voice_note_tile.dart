import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../../core/followup.dart';
import '../../../core/theme.dart';
import '../../../l10n/gen/app_localizations.dart';
import 'voice_storage.dart';

/// One voice note: play / pause, seek bar, length, delete.
class VoiceNoteTile extends StatefulWidget {
  const VoiceNoteTile({
    super.key,
    required this.relativePath,
    required this.storage,
    this.durationMs,
    this.index = 1,
    this.onDelete,
  });

  final String relativePath;
  final VoiceStorage storage;
  final int? durationMs;
  final int index;
  final VoidCallback? onDelete;

  @override
  State<VoiceNoteTile> createState() => _VoiceNoteTileState();
}

class _VoiceNoteTileState extends State<VoiceNoteTile> {
  AudioPlayer? _player;
  final _subs = <StreamSubscription<Object?>>[];
  PlayerState _state = PlayerState.stopped;
  Duration _position = Duration.zero;
  Duration? _duration;
  bool _missing = false;

  @override
  void initState() {
    super.initState();
    if (widget.durationMs != null) {
      _duration = Duration(milliseconds: widget.durationMs!);
    }
  }

  Future<AudioPlayer> _ensurePlayer() async {
    final existing = _player;
    if (existing != null) return existing;
    final player = AudioPlayer();
    await player.setReleaseMode(ReleaseMode.stop);
    _subs.add(player.onPlayerStateChanged.listen((s) {
      if (mounted) setState(() => _state = s);
    }));
    _subs.add(player.onPositionChanged.listen((p) {
      if (mounted) setState(() => _position = p);
    }));
    _subs.add(player.onDurationChanged.listen((d) {
      if (mounted && d > Duration.zero) setState(() => _duration = d);
    }));
    _subs.add(player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _position = Duration.zero);
    }));
    _player = player;
    return player;
  }

  Future<void> _toggle() async {
    if (_state == PlayerState.playing) {
      await _player?.pause();
      return;
    }
    if (!await widget.storage.exists(widget.relativePath)) {
      if (mounted) setState(() => _missing = true);
      return;
    }
    final player = await _ensurePlayer();
    if (_state == PlayerState.paused) {
      await player.resume();
    } else {
      final path = await widget.storage.absolute(widget.relativePath);
      await player.play(DeviceFileSource(path));
    }
  }

  Future<void> _seek(double ms) async {
    final player = await _ensurePlayer();
    await player.seek(Duration(milliseconds: ms.round()));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final playing = _state == PlayerState.playing;
    final total = _duration ?? Duration.zero;
    final maxMs = total.inMilliseconds <= 0 ? 1.0 : total.inMilliseconds.toDouble();
    final posMs = _position.inMilliseconds.toDouble().clamp(0.0, maxMs);

    return Container(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: Radii.controlAll,
      ),
      padding: const EdgeInsetsDirectional.fromSTEB(Space.xs, Space.xs, Space.xs, Space.xs),
      child: Row(
        children: [
          IconButton(
            tooltip: playing ? l.voicePause : l.voicePlay,
            onPressed: _missing ? null : _toggle,
            icon: Icon(playing ? Icons.pause_circle : Icons.play_circle,
                size: 32, color: scheme.onPrimaryContainer),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: Space.sm),
                  child: Text(
                    _missing ? l.voiceFileMissing : l.voiceNoteNumber(widget.index),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge
                        ?.copyWith(color: _missing ? scheme.error : null),
                  ),
                ),
                SizedBox(
                  height: 32,
                  child: Slider(
                    value: posMs,
                    max: maxMs,
                    onChanged: _missing || total == Duration.zero
                        ? null
                        : (v) => setState(
                            () => _position = Duration(milliseconds: v.round())),
                    onChangeEnd: _missing ? null : _seek,
                  ),
                ),
              ],
            ),
          ),
          Text(
            playing || _position > Duration.zero
                ? formatDuration(_position)
                : formatDuration(total),
            style: tabular(theme.textTheme.labelMedium),
          ),
          if (widget.onDelete != null)
            IconButton(
              tooltip: l.delete,
              onPressed: widget.onDelete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
    );
  }
}
