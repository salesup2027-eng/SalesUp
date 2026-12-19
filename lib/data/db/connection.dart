import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'database.dart';

const dbFileName = 'salesup.db';

final _hexKey = RegExp(r'^[0-9a-f]{64}$');

/// 32 random bytes as 64 lowercase hex characters.
String generateHexKey() {
  final r = Random.secure();
  return List.generate(32, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'))
      .join();
}

/// Opens [file] with SQLite3MultipleCiphers and the given key. Throws if the
/// cipher library is missing or the key is wrong.
QueryExecutor encryptedExecutor(File file, String hexKey,
    {bool inBackground = true}) {
  if (!_hexKey.hasMatch(hexKey)) {
    throw ArgumentError('Database key must be 64 hex characters');
  }
  void setup(dynamic raw) {
    final cipher = raw.select('PRAGMA cipher;') as List;
    if (cipher.isEmpty) {
      throw StateError(
          'SQLite3MultipleCiphers is not available; the database cannot be encrypted.');
    }
    raw.execute("PRAGMA hexkey = '$hexKey';");
    // Fails immediately if the key is wrong.
    raw.select('SELECT count(*) FROM sqlite_master;');
  }

  return inBackground
      ? NativeDatabase.createInBackground(file, setup: setup)
      : NativeDatabase(file, setup: setup);
}

/// Stores the database key in Android Keystore-backed secure storage.
class DbKeyStore {
  DbKeyStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  static const _keyName = 'salesup_db_key_v1';
  final FlutterSecureStorage _storage;

  /// The stored key, or null.
  Future<String?> read() => _storage.read(key: _keyName);

  Future<String> getOrCreate({required bool databaseExists}) async {
    final existing = await _storage.read(key: _keyName);
    if (existing != null) return existing;
    if (databaseExists) {
      throw StateError(
          'The database exists but its encryption key is missing. Restore from a SalesUp backup.');
    }
    final key = generateHexKey();
    await _storage.write(key: _keyName, value: key);
    return key;
  }
}

/// Opens the app's encrypted database and runs migrations/seeding.
Future<AppDatabase> openAppDatabase() async {
  final dir = await getApplicationSupportDirectory();
  final file = File('${dir.path}/$dbFileName');
  final key = await DbKeyStore().getOrCreate(databaseExists: file.existsSync());
  final db = AppDatabase(encryptedExecutor(file, key));
  await db.customSelect('SELECT 1').get(); // force open now
  return db;
}
