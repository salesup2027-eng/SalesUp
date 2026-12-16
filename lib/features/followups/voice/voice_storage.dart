import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/ids.dart';

/// Voice notes live in the app's private storage (next to the database),
/// in `voice_notes/`. The database stores the path relative to that folder,
/// so a backup can be restored on another phone.
class VoiceStorage {
  const VoiceStorage();

  static const folder = 'voice_notes';

  Future<Directory> _root() => getApplicationSupportDirectory();

  /// A new, unused relative path: `voice_notes/<uuid>.m4a`.
  Future<String> newRelativePath() async {
    final dir = Directory(p.join((await _root()).path, folder));
    if (!dir.existsSync()) await dir.create(recursive: true);
    return '$folder/${newId()}.m4a';
  }

  /// Absolute path of a stored [relative] path.
  Future<String> absolute(String relative) async =>
      p.join((await _root()).path, relative);

  Future<bool> exists(String relative) async =>
      File(await absolute(relative)).existsSync();

  /// Deletes a file that was never saved with an interaction.
  Future<void> deleteUnsaved(String relative) async {
    final f = File(await absolute(relative));
    if (f.existsSync()) await f.delete();
  }
}

final voiceStorageProvider = Provider<VoiceStorage>((ref) => const VoiceStorage());
