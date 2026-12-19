import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:salesup/core/ledger.dart';
import 'package:salesup/data/daos/ledger_dao.dart';
import 'package:salesup/data/db/connection.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/features/backup/backup_service.dart';

/// Phone A makes a backup; phone B (another key, fresh install) restores it.
void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('salesup_backup'));
  tearDown(() => root.deleteSync(recursive: true));

  ({BackupService service, String key, String dir}) phone(String name) {
    final dir = p.join(root.path, name);
    Directory(p.join(dir, 'voice_notes')).createSync(recursive: true);
    final key = generateHexKey();
    return (
      service: BackupService(
          supportDir: dir, tempDir: p.join(dir, 'tmp'), deviceHexKey: key),
      key: key,
      dir: dir,
    );
  }

  AppDatabase open(String dir, String key) => AppDatabase(
      encryptedExecutor(File(p.join(dir, 'salesup.db')), key, inBackground: false));

  Future<void> seedPhoneA(AppDatabase db, String dir) async {
    await db.into(db.customers).insert(CustomersCompanion.insert(
        code: 'C-0001', name: 'Port Sudan Power', notes: const Value('keep')));
    final c = await db.select(db.customers).getSingle();
    await LedgerDao(db).insert(LedgerDraft(
        customerId: c.id,
        kind: LedgerKind.invoice,
        entryDate: '2026-12-01',
        amount: 1000000,
        currency: 'SDG'));
    File(p.join(dir, 'voice_notes', 'n1.m4a')).writeAsBytesSync([1, 2, 3, 4]);
  }

  test('backup from phone A restores fully on phone B with the password',
      () async {
    final a = phone('a');
    final dbA = open(a.dir, a.key);
    await seedPhoneA(dbA, a.dir);
    final file = await a.service.create(dbA, "p@ss 'word'",
        now: DateTime.utc(2026, 12, 19, 14, 30));
    await dbA.close();
    expect(p.basename(file.path), 'SalesUp_Backup_2026-12-19_1430.salesup');

    // The file is encrypted: no plain header, no readable name.
    final bytes = file.readAsBytesSync();
    expect(String.fromCharCodes(bytes.take(15)), isNot('SQLite format 3'));
    expect(String.fromCharCodes(bytes).contains('Port Sudan Power'), isFalse);

    final info = await a.service.inspect(file, "p@ss 'word'");
    expect(info.customers, 1);
    expect(info.ledgerEntries, 1);
    expect(info.voiceNotes, 1);
    expect(info.schemaVersion, 4);

    // Phone B: its own key and some data of its own.
    final b = phone('b');
    var dbB = open(b.dir, b.key);
    await dbB.into(dbB.customers).insert(
        CustomersCompanion.insert(code: 'C-0009', name: 'Will be replaced'));
    final copy = await file.copy(p.join(root.path, 'received.salesup'));
    await b.service.prepareRestore(dbB, copy, "p@ss 'word'");
    await dbB.close();
    await b.service.commitRestore();
    dbB = open(b.dir, b.key);
    final customers = await dbB.select(dbB.customers).get();
    expect(customers.map((c) => c.name), ['Port Sudan Power']);
    expect(customers.single.notes, 'keep');
    final balances = await LedgerDao(dbB)
        .watchCustomerBalances(customers.single.id, today: '2026-12-19')
        .first;
    expect(balances.single.balance, 1000000);
    expect(File(p.join(b.dir, 'voice_notes', 'n1.m4a')).readAsBytesSync(),
        [1, 2, 3, 4]);
    // No backup tables left in the restored database.
    final tables = await dbB
        .customSelect("SELECT name FROM sqlite_master WHERE name LIKE 'backup_%'")
        .get();
    expect(tables, isEmpty);
    // A safety copy of phone B's old data was kept.
    expect(File(p.join(b.dir, BackupService.safetyDbName)).existsSync(), isTrue);
    await dbB.close();
  });

  test('wrong password changes nothing', () async {
    final a = phone('a');
    final dbA = open(a.dir, a.key);
    await seedPhoneA(dbA, a.dir);
    final file = await a.service.create(dbA, 'right');
    await expectLater(
        a.service.inspect(file, 'wrong'),
        throwsA(isA<BackupException>().having((e) => e.error, 'error',
            BackupError.wrongPasswordOrNotBackup)));
    await expectLater(a.service.prepareRestore(dbA, file, 'wrong'),
        throwsA(isA<BackupException>()));
    expect(await dbA.select(dbA.customers).get(), hasLength(1));
    expect(File(p.join(a.dir, 'restore_ready.db')).existsSync(), isFalse);
    await dbA.close();
  });

  test('a file that is not a backup is refused', () async {
    final a = phone('a');
    final junk = File(p.join(root.path, 'photo.jpg'))
      ..writeAsBytesSync(List.filled(4096, 7));
    await expectLater(a.service.inspect(junk, 'x'),
        throwsA(isA<BackupException>()));
  });

  test('a backup from a newer app version is refused', () async {
    final a = phone('a');
    final dbA = open(a.dir, a.key);
    await seedPhoneA(dbA, a.dir);
    final file = await a.service.create(dbA, 'pw');
    await dbA.close();
    await expectLater(
        a.service.inspect(file, 'pw', appSchema: 3),
        throwsA(isA<BackupException>()
            .having((e) => e.error, 'error', BackupError.newerVersion)));
  });
}
