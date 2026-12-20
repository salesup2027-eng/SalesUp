import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sql;

import '../../core/app_info.dart';
import '../../core/clock.dart';
import '../../core/ids.dart';
import '../../data/db/database.dart';

/// Why a backup could not be made, read or restored.
enum BackupError {
  /// Wrong password, or the file is not a SalesUp backup at all (an
  /// encrypted file cannot tell the two apart).
  wrongPasswordOrNotBackup,

  /// It opens, but it is not a SalesUp backup.
  notABackup,

  /// Made by a newer SalesUp; update the app first.
  newerVersion,

  /// The phone has no free space.
  storageFull,
}

class BackupException implements Exception {
  const BackupException(this.error, [this.detail]);
  final BackupError error;
  final Object? detail;

  @override
  String toString() => 'BackupException($error, $detail)';
}

/// What a backup file holds (shown before a restore).
class BackupInfo {
  const BackupInfo({
    required this.createdAt,
    required this.appVersion,
    required this.schemaVersion,
    required this.customers,
    required this.followUps,
    required this.ledgerEntries,
    required this.reminders,
    required this.voiceNotes,
    this.lastChange,
  });

  /// UTC ISO-8601.
  final String createdAt;
  final String appVersion;
  final int schemaVersion;
  final int customers;
  final int followUps;
  final int ledgerEntries;
  final int reminders;
  final int voiceNotes;

  /// Newest `updated_at` among customers and follow-ups (UTC ISO-8601).
  final String? lastChange;

  static BackupInfo fromMeta(Map<String, String> m) => BackupInfo(
        createdAt: m['created_at'] ?? '',
        appVersion: m['app_version'] ?? '',
        schemaVersion: int.tryParse(m['schema_version'] ?? '') ?? 0,
        customers: int.tryParse(m['customers'] ?? '') ?? 0,
        followUps: int.tryParse(m['follow_ups'] ?? '') ?? 0,
        ledgerEntries: int.tryParse(m['ledger_entries'] ?? '') ?? 0,
        reminders: int.tryParse(m['reminders'] ?? '') ?? 0,
        voiceNotes: int.tryParse(m['voice_notes'] ?? '') ?? 0,
        lastChange: m['last_change'],
      );
}

/// Backup file format: one SQLite3MultipleCiphers database, encrypted with
/// the backup password (not the phone's key, which a new phone does not
/// have). It is a copy of the app database plus two extra tables:
/// `backup_meta` (key/value) and `backup_files` (voice notes as blobs).
abstract final class BackupFormat {
  static const extension = '.salesup';
  static const magic = 'salesup-backup';
  static const version = '1';
  static const metaTable = 'backup_meta';
  static const filesTable = 'backup_files';
}

/// `SalesUp_Backup_2026-12-19_1430.salesup` (Khartoum time).
String backupFileName(DateTime khartoumNow) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'SalesUp_Backup_${isoDate(khartoumNow)}_'
      '${two(khartoumNow.hour)}${two(khartoumNow.minute)}${BackupFormat.extension}';
}

/// `'` → `''` for a SQL string literal (PRAGMA cannot take parameters).
String _quote(String s) => "'${s.replaceAll("'", "''")}'";

bool _isNoSpace(Object e) =>
    (e is FileSystemException && (e.osError?.errorCode == 28)) ||
    (e is sql.SqliteException && (e.resultCode == 13)) ||
    '$e'.contains('No space left') ||
    '$e'.contains('SQLITE_FULL') ||
    '$e'.contains('database or disk is full');

/// Makes, reads and restores backups. [supportDir] holds the database file
/// and the `voice_notes/` folder; [tempDir] is for files being made.
class BackupService {
  BackupService({
    required this.supportDir,
    required this.tempDir,
    required this.deviceHexKey,
    this.dbFileName = 'salesup.db',
  });

  final String supportDir;
  final String tempDir;

  /// The phone's database key (64 hex characters).
  final String deviceHexKey;
  final String dbFileName;

  static const voiceFolder = 'voice_notes';
  static const safetyDbName = 'salesup_before_restore.db';
  static const safetyVoiceFolder = 'voice_notes_before_restore';
  static const _restoreDb = 'restore_ready.db';
  static const _restoreVoice = 'voice_notes_restore_ready';

  String get dbPath => p.join(supportDir, dbFileName);

  /// Copies the open [db] into a new backup file protected by [password]
  /// and returns it. The app keeps working while it runs.
  Future<File> create(AppDatabase db, String password, {DateTime? now}) async {
    if (password.isEmpty) throw ArgumentError('Backup password is empty');
    now ??= khartoumNow();
    final out = File(p.join(tempDir, backupFileName(now)));
    try {
      await Directory(tempDir).create(recursive: true);
      if (out.existsSync()) await out.delete();
      // A consistent copy of the live database, still with the phone key.
      await db.customStatement('VACUUM INTO ?', [out.path]);
      final key = deviceHexKey;
      final voiceDir = p.join(supportDir, voiceFolder);
      final path = out.path;
      final createdAt = nowUtcIso();
      final schema = db.schemaVersion;
      await _runFinishBackup(path, key, password, voiceDir, createdAt, schema);
      return out;
    } catch (e) {
      if (out.existsSync()) {
        try {
          out.deleteSync();
        } catch (_) {}
      }
      if (_isNoSpace(e)) throw BackupException(BackupError.storageFull, e);
      rethrow;
    }
  }

  /// Reads what [file] holds, checking the password. Throws
  /// [BackupException] when it cannot be used.
  Future<BackupInfo> inspect(File file, String password, {int? appSchema}) {
    return _runInspect(file.path, password, appSchema);
  }

  /// Step 1 of a restore, while the app database is still open: keeps a
  /// safety copy of today's data, then prepares the backup (voice notes
  /// unpacked, re-encrypted with the phone key) next to the database.
  Future<BackupInfo> prepareRestore(
      AppDatabase db, File backup, String password) async {
    final info = await inspect(backup, password, appSchema: db.schemaVersion);
    try {
      final safety = File(p.join(supportDir, safetyDbName));
      if (safety.existsSync()) await safety.delete();
      await db.customStatement('VACUUM INTO ?', [safety.path]);
      await _copyDir(Directory(p.join(supportDir, voiceFolder)),
          Directory(p.join(supportDir, safetyVoiceFolder)));

      final ready = File(p.join(supportDir, _restoreDb));
      if (ready.existsSync()) await ready.delete();
      await backup.copy(ready.path);
      final readyPath = ready.path;
      final voiceOut = p.join(supportDir, _restoreVoice);
      final key = deviceHexKey;
      final deviceId = DeviceIdHolder.value;
      await _runUnpackBackup(readyPath, password, key, voiceOut, deviceId);
      return info;
    } catch (e) {
      await _cleanupPrepared();
      if (_isNoSpace(e)) throw BackupException(BackupError.storageFull, e);
      rethrow;
    }
  }

  /// Step 2, after the app database is closed: puts the prepared data in
  /// place. The caller then opens the database again.
  Future<void> commitRestore() async {
    final ready = File(p.join(supportDir, _restoreDb));
    if (!ready.existsSync()) {
      throw StateError('No prepared restore');
    }
    for (final suffix in ['', '-wal', '-shm', '-journal']) {
      final f = File('$dbPath$suffix');
      if (f.existsSync()) await f.delete();
    }
    await ready.rename(dbPath);
    final voice = Directory(p.join(supportDir, voiceFolder));
    if (voice.existsSync()) await voice.delete(recursive: true);
    final readyVoice = Directory(p.join(supportDir, _restoreVoice));
    if (readyVoice.existsSync()) {
      await readyVoice.rename(voice.path);
    } else {
      await voice.create(recursive: true);
    }
  }

  /// Removes a prepared restore that will not be used.
  Future<void> cancelRestore() => _cleanupPrepared();

  Future<void> _cleanupPrepared() async {
    final ready = File(p.join(supportDir, _restoreDb));
    if (ready.existsSync()) await ready.delete();
    final readyVoice = Directory(p.join(supportDir, _restoreVoice));
    if (readyVoice.existsSync()) await readyVoice.delete(recursive: true);
  }

  static Future<void> _copyDir(Directory from, Directory to) async {
    if (to.existsSync()) await to.delete(recursive: true);
    await to.create(recursive: true);
    if (!from.existsSync()) return;
    await for (final e in from.list()) {
      if (e is File) await e.copy(p.join(to.path, p.basename(e.path)));
    }
  }
}

// ---- Run in a background isolate ----

void _finishBackup(String path, String deviceKey, String password,
    String voiceDir, String createdAt, int schema) {
  final raw = sql.sqlite3.open(path);
  try {
    raw.execute('PRAGMA hexkey = ${_quote(deviceKey)}');
    int count(String table) {
      try {
        return raw
            .select('SELECT COUNT(*) AS n FROM $table WHERE deleted_at IS NULL')
            .first['n'] as int;
      } on sql.SqliteException {
        return 0;
      }
    }

    String? lastChange;
    try {
      lastChange = raw.select('SELECT MAX(u) AS u FROM ('
          'SELECT MAX(updated_at) AS u FROM customers UNION ALL '
          'SELECT MAX(updated_at) FROM interactions)').first['u'] as String?;
    } on sql.SqliteException {
      lastChange = null;
    }

    raw.execute('CREATE TABLE ${BackupFormat.metaTable} '
        '(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
    raw.execute('CREATE TABLE ${BackupFormat.filesTable} '
        '(path TEXT PRIMARY KEY, data BLOB NOT NULL)');
    var voiceNotes = 0;
    final dir = Directory(voiceDir);
    if (dir.existsSync()) {
      final insert = raw.prepare(
          'INSERT INTO ${BackupFormat.filesTable} (path, data) VALUES (?, ?)');
      try {
        for (final e in dir.listSync()) {
          if (e is! File) continue;
          insert.execute([
            '${BackupService.voiceFolder}/${p.basename(e.path)}',
            e.readAsBytesSync(),
          ]);
          voiceNotes++;
        }
      } finally {
        insert.dispose();
      }
    }
    final meta = {
      'magic': BackupFormat.magic,
      'format': BackupFormat.version,
      'created_at': createdAt,
      'app_version': appVersion,
      'schema_version': '$schema',
      'customers': '${count('customers')}',
      'follow_ups': '${count('interactions')}',
      'ledger_entries': '${count('ledger_entries')}',
      'reminders': '${count('reminders')}',
      'voice_notes': '$voiceNotes',
      'last_change': ?lastChange,
    };
    final put = raw.prepare(
        'INSERT INTO ${BackupFormat.metaTable} (key, value) VALUES (?, ?)');
    try {
      meta.forEach((k, v) => put.execute([k, v]));
    } finally {
      put.dispose();
    }
    // From now on only the backup password opens the file.
    raw.execute('PRAGMA rekey = ${_quote(password)}');
  } finally {
    raw.dispose();
  }
}

sql.Database _openWithPassword(String path, String password) {
  final raw = sql.sqlite3.open(path, mode: sql.OpenMode.readWrite);
  try {
    raw.execute('PRAGMA key = ${_quote(password)}');
    raw.select('SELECT COUNT(*) FROM sqlite_master');
    return raw;
  } on sql.SqliteException catch (e) {
    raw.dispose();
    throw BackupException(BackupError.wrongPasswordOrNotBackup, e);
  }
}

Map<String, String> _readMeta(sql.Database raw) {
  try {
    final rows = raw.select('SELECT key, value FROM ${BackupFormat.metaTable}');
    final meta = {
      for (final r in rows) r['key'] as String: r['value'] as String,
    };
    if (meta['magic'] != BackupFormat.magic) {
      throw const BackupException(BackupError.notABackup);
    }
    return meta;
  } on sql.SqliteException catch (e) {
    throw BackupException(BackupError.notABackup, e);
  }
}

void _unpackBackup(String path, String password, String deviceKey,
    String voiceOut, String deviceId) {
  final raw = _openWithPassword(path, password);
  try {
    final meta = _readMeta(raw);
    final dir = Directory(voiceOut);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    for (final r
        in raw.select('SELECT path, data FROM ${BackupFormat.filesTable}')) {
      final name = p.basename(r['path'] as String);
      File(p.join(voiceOut, name)).writeAsBytesSync(r['data'] as List<int>);
    }
    // This phone keeps its own device id (rows it writes from now on), and
    // the restored data counts as backed up at the backup's date.
    final now = nowUtcIso();
    final put = raw.prepare('INSERT OR REPLACE INTO settings '
        '(key, value, updated_at, device_id) VALUES (?, ?, ?, ?)');
    try {
      put.execute(['device_id', deviceId, now, deviceId]);
      if (meta['created_at'] case final created?) {
        put.execute(['last_backup_at', created, now, deviceId]);
      }
    } finally {
      put.dispose();
    }
    raw.execute('DROP TABLE ${BackupFormat.filesTable}');
    raw.execute('DROP TABLE ${BackupFormat.metaTable}');
    raw.execute('PRAGMA hexrekey = ${_quote(deviceKey)}');
  } finally {
    raw.dispose();
  }
  // Give back the space the voice notes used.
  final again = sql.sqlite3.open(path);
  try {
    again.execute('PRAGMA hexkey = ${_quote(deviceKey)}');
    again.execute('VACUUM');
  } finally {
    again.dispose();
  }
}

// Isolate entry points. They are top-level and not async on purpose: a
// closure made inside an async method also captures that method's state
// (its Future completer, `this`, the database), which cannot be sent to
// another isolate ("SendPort.send() restrictions" on the phone).

Future<void> _runFinishBackup(String path, String key, String password,
        String voiceDir, String createdAt, int schema) =>
    Isolate.run(
        () => _finishBackup(path, key, password, voiceDir, createdAt, schema));

Future<void> _runUnpackBackup(String path, String password, String key,
        String voiceOut, String deviceId) =>
    Isolate.run(() => _unpackBackup(path, password, key, voiceOut, deviceId));

Future<BackupInfo> _runInspect(String path, String password, int? appSchema) =>
    Isolate.run(() {
      final raw = _openWithPassword(path, password);
      try {
        final info = BackupInfo.fromMeta(_readMeta(raw));
        if (appSchema != null && info.schemaVersion > appSchema) {
          throw BackupException(BackupError.newerVersion, info.appVersion);
        }
        return info;
      } finally {
        raw.dispose();
      }
    });
