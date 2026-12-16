import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/data/db/seed.dart';
import 'package:salesup/data/db/connection.dart';
import 'package:salesup/data/db/database.dart';

void main() {
  late Directory dir;

  setUp(() async => dir = await Directory.systemTemp.createTemp('salesup_enc'));
  tearDown(() async => dir.delete(recursive: true));

  test('database file is encrypted and unreadable without the key', () async {
    final file = File('${dir.path}/salesup.db');
    final key = generateHexKey();
    expect(key, matches(RegExp(r'^[0-9a-f]{64}$')));

    final db = AppDatabase(encryptedExecutor(file, key, inBackground: false));
    expect(await db.select(db.lookups).get(), hasLength(lookupSeed.length));
    await db.into(db.customers).insert(
        CustomersCompanion.insert(code: 'C-0001', name: 'Secret Customer'));
    await db.close();

    // The file has no plain SQLite header and no readable customer name.
    final bytes = await file.readAsBytes();
    expect(String.fromCharCodes(bytes.take(15)), isNot('SQLite format 3'));
    expect(String.fromCharCodes(bytes).contains('Secret Customer'), isFalse);

    // No key: cannot be read.
    final noKey = AppDatabase(NativeDatabase(file));
    await expectLater(noKey.select(noKey.customers).get(), throwsA(anything));
    try {
      await noKey.close();
    } catch (_) {}

    // Wrong key: cannot be read.
    final wrong = AppDatabase(
        encryptedExecutor(file, generateHexKey(), inBackground: false));
    await expectLater(wrong.select(wrong.customers).get(), throwsA(anything));
    try {
      await wrong.close();
    } catch (_) {}

    // Right key: data survives a reopen (restart).
    final again = AppDatabase(encryptedExecutor(file, key, inBackground: false));
    final rows = await again.select(again.customers).get();
    expect(rows.single.name, 'Secret Customer');
    await again.close();
  });

  test('rejects malformed keys', () {
    expect(() => encryptedExecutor(File('${dir.path}/x.db'), "abc'; --"),
        throwsArgumentError);
  });
}
