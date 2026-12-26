import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/customer_code.dart';
import 'package:salesup/data/daos/customers_dao.dart';
import 'package:salesup/data/daos/lookups_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/features/export/excel_export.dart';
import 'package:salesup/features/export/workbook_export.dart';
import 'package:salesup/features/export/workbook_export_sheet.dart';
import 'package:salesup/features/export/xlsx_polish.dart';
import 'package:salesup/features/import/customer_import.dart';
import 'package:salesup/features/import/import_template.dart';
import 'package:salesup/features/import/sheet_reader.dart';

RawSheet _csv(String text) =>
    readSheets(Uint8List.fromList(utf8.encode(text))).single;

ImportPlan _plan(RawSheet s,
        {List<Customer> existing = const [],
        List<Lookup> lookups = const [],
        bool create = true}) =>
    buildImportPlan(s, detectLayout(s),
        existing: existing, lookups: lookups, createMissingLookups: create);

Uint8List _xlsx(String sheetXml, {String? styles, String? strings}) =>
    writeZip([
      ZipEntry(
          'xl/workbook.xml',
          utf8.encode('<workbook><sheets><sheet name="A&amp;B" sheetId="1" '
              'r:id="rId1"/><sheet name="H" sheetId="2" state="hidden" '
              'r:id="rId1"/></sheets></workbook>')),
      ZipEntry(
          'xl/_rels/workbook.xml.rels',
          utf8.encode('<Relationships><Relationship Id="rId1" '
              'Target="worksheets/sheet1.xml"/></Relationships>')),
      ZipEntry('xl/worksheets/sheet1.xml', utf8.encode(sheetXml)),
      if (styles != null) ZipEntry('xl/styles.xml', utf8.encode(styles)),
      if (strings != null)
        ZipEntry('xl/sharedStrings.xml', utf8.encode(strings)),
    ]);

void main() {
  group('reader', () {
    test('strings, numbers, dates, formulas, gaps and prefixed tags', () {
      final bytes = _xlsx(
        '<x:worksheet><x:sheetData>'
        '<x:row r="1"><x:c r="A1" t="s"><x:v>0</x:v></x:c>'
        '<x:c r="C1" t="inlineStr"><x:is><x:t>Phone</x:t></x:is></x:c></x:row>'
        '<x:row r="3"><x:c r="A3" t="str"><x:f>B1</x:f><x:v>a &amp; b</x:v>'
        '</x:c><x:c r="B3" s="1"/><x:c r="C3"><x:v>9.12000001E8</x:v></x:c>'
        '<x:c r="D3" s="1"><x:v>46357</x:v></x:c>'
        '<x:c r="E3" t="e"><x:v>#N/A</x:v></x:c></x:row>'
        '</x:sheetData></x:worksheet>',
        styles: '<styleSheet><numFmts><numFmt numFmtId="170" '
            'formatCode="dd/mm/yyyy"/></numFmts><cellXfs><xf numFmtId="0"/>'
            '<xf numFmtId="170"/></cellXfs></styleSheet>',
        strings: '<sst><si><r><t>Na</t></r><r><t>me</t></r>'
            '<rPh><t>x</t></rPh></si></sst>',
      );
      final s = readSheets(bytes).single;
      expect(s.name, 'A&B');
      expect(s.rows, [
        ['Name', '', 'Phone'],
        <String>[],
        ['a & b', '', '912000001', '2026-12-01'],
      ]);
    });

    test('csv: quotes, semicolons, direction marks', () {
      final s = _csv('\uFEFFالاسم;الهاتف\r\n"علي; ""أ""";\u20660912000001\u2069\r\n');
      expect(s.rows, [
        ['الاسم', 'الهاتف'],
        ['علي; "أ"', '0912000001'],
      ]);
    });

    test('unusable files give a clear reason', () {
      Matcher problem(SheetReadProblem p) => throwsA(isA<SheetReadException>()
          .having((e) => e.problem, 'problem', p));
      Uint8List b(List<int> v) => Uint8List.fromList(v);
      expect(() => readSheets(b([0xD0, 0xCF, 0x11, 0xE0, 1])),
          problem(SheetReadProblem.oldOrProtected));
      expect(() => readSheets(b([0x50, 0x4B, 3, 4, 9])),
          problem(SheetReadProblem.notSpreadsheet));
      expect(() => readSheets(b([0x25, 0x50, 0x44, 0x46, 0, 1])),
          problem(SheetReadProblem.notSpreadsheet));
      expect(() => readSheets(b([0xC7, 0xE1, 0x2C])),
          problem(SheetReadProblem.csvEncoding));
      expect(() => readSheets(b(const [])), problem(SheetReadProblem.empty));
      expect(() => readSheets(_xlsx('<worksheet><sheetData/></worksheet>')),
          problem(SheetReadProblem.empty));
    });
  });

  group('columns', () {
    test('every exported and template title is recognised', () {
      const computed = {
        'Total Contacts', 'Last Contact', 'Next Follow-up',
        'Interested in (products)', 'Owns (products)', //
      };
      for (final (en, ar) in [
        ...customerHeaders,
        for (final c in customerCols) (c.en, c.ar),
        for (final c in templateColumns) (c.$1, c.$2),
      ]) {
        if (computed.contains(en)) {
          expect(fieldForHeader(en), isNull, reason: en);
          expect(fieldForHeader(ar), isNull, reason: ar);
          continue;
        }
        expect(fieldForHeader(en)?.$1, isNotNull, reason: en);
        expect(fieldForHeader(ar)?.$1, fieldForHeader(en)!.$1, reason: ar);
      }
    });

    test('title rows above, long and bilingual titles, two phone columns', () {
      final s = _csv('Customers of Port Sudan,,,\n,,,\n'
          'No,Customer Name / اسم العميل,Mobile number of customer,Phone\n'
          '1,Ali,0912000001,0123000001\n');
      final l = detectLayout(s);
      expect(l.headerRow, 2);
      expect(l.columns, [
        null,
        ImportField.name,
        ImportField.phone2,
        ImportField.phone,
      ]);
    });

    test('no titles: found by content; "Contact" holding numbers is a phone',
        () {
      final l = detectLayout(_csv('1,Ali Omer,0912000001\n2,Sara,912000002\n'));
      expect(l.headerRow, -1);
      expect(l.columns, [null, ImportField.name, ImportField.phone]);
      final c = detectLayout(_csv('Name,Contact\nAli,0912000001\n'));
      expect(c.columns, [ImportField.name, ImportField.phone]);
    });

    test('a field moves when another column takes it', () {
      const l = ImportLayout(
          headerRow: 0, columns: [ImportField.name, ImportField.notes, null]);
      expect(l.withColumn(2, ImportField.name).columns,
          [null, ImportField.notes, ImportField.name]);
      expect(l.withColumn(2, ImportField.notes).columns,
          [ImportField.name, ImportField.notes, ImportField.notes]);
    });
  });

  test('values: phones, dates, blanks', () {
    expect(splitPhones('0912000001 / 0123000001').map((e) => e.$2),
        ['+249912000001', '+249123000001']);
    expect(splitPhones('٠٩١٢٠٠٠٠٠١').single.$2, '+249912000001');
    expect(splitPhones('0912 000 001').single.$2, '+249912000001');
    expect(splitPhones('0912000001 0123000001'), hasLength(2));
    expect(splitPhones('call me'), isEmpty);
    expect(parseImportDate('5/12/2026'), '2026-12-05');
    expect(parseImportDate('12/25/2026'), '2026-12-25');
    expect(parseImportDate('٠٥-١٢-٢٦'), '2026-12-05');
    expect(parseImportDate('2026-12-05 10:00'), '2026-12-05');
    expect(parseImportDate('46357'), '2026-12-01');
    expect(parseImportDate('31/02/2026'), isNull);
    expect(parseImportDate('soon'), isNull);
    for (final v in ['-', ' N/A ', 'لا يوجد', '--']) {
      expect(importValue(v), '');
    }
  });

  group('with a database', () {
    late AppDatabase db;
    late CustomersDao dao;
    const codes = CodeSettings();
    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      dao = CustomersDao(db);
    });
    tearDown(() => db.close());

    Future<List<Customer>> all() => db.select(db.customers).get();
    Future<List<Lookup>> lookups() => LookupsDao(db).getAll();
    Future<CustomerImportOutcome> run(ImportPlan p, {bool fill = false}) =>
        dao.importAll(
          newCustomers: [
            for (final r in p.rows)
              if (r.kind == ImportRowKind.ready)
                CustomerImportItem(r.draft, code: r.code),
          ],
          newLookups: usedLookups(
              p.missingLookups,
              p.rows
                  .where((r) => r.kind == ImportRowKind.ready)
                  .map((r) => r.draft)),
          fill: [
            if (fill)
              for (final r in p.rows)
                if (r.kind == ImportRowKind.existing) (r.match!.id, r.draft),
          ],
          codes: codes,
        );

    test("Ahmed's workbook: sheet, IDs, dates and lists", () async {
      final sheets = readSheets(
          File('docs/Customer Follow-Up System.xlsx').readAsBytesSync());
      final s = sheets[bestSheetIndex(sheets)];
      expect(s.name, 'Customers');
      final p = _plan(s, lookups: await lookups());
      expect(p.missingLookups, isEmpty);
      expect(p.rows.map((r) => r.kind).toSet(), {ImportRowKind.ready});
      expect(p.rows, hasLength(3));
      await run(p);
      final c = (await all()).firstWhere((c) => c.code == 'C-0001');
      expect(c.name, 'Osman Hassan');
      expect(c.phone, '+249912000001');
      expect(c.dateAdded, '2026-12-01');
      expect(c.city, 'Abu Hamad');
      final ids = {for (final l in await lookups()) l.id: l.code};
      expect(ids[c.categoryId], 'GENSETS');
      expect(ids[c.sourceId], 'REFERRAL');

      // The same file again: nobody is added twice.
      final again = _plan(s, existing: await all(), lookups: await lookups());
      expect(again.rows.map((r) => r.kind).toSet(), {ImportRowKind.existing});
    });

    for (final arabic in [false, true]) {
      test('the app\'s own export comes back whole (arabic: $arabic)',
          () async {
        final look = await lookups();
        String id(String code) => look.firstWhere((l) => l.code == code).id;
        await dao.insert(
            CustomerDraft(
              name: 'شركة النيل',
              nameAlt: 'Nile Co',
              phone: '+249912000009',
              phone2: '+249123000009',
              whatsapp: '+201001234567',
              email: 'a@b.sd',
              city: 'Port Sudan',
              state: 'Red Sea',
              address: 'Street 1',
              contactPerson: 'Omer',
              jobTitle: 'Manager',
              categoryId: id('SOLAR'),
              productIds: [id('SOLAR'), id('GENSETS')],
              sourceId: id('REFERRAL'),
              classId: id('A'),
              typeId: id('COMPANY'),
              statusId: id('CLOSING'),
              dateAdded: '2026-11-30',
              accountManager: 'Ahmed',
              commercialRegNo: '77',
              taxNo: '88',
              creditLimit: 1500.5,
              creditCurrency: 'USD',
              paymentTerms: '30 days',
              notes: 'line 1\nline 2',
            ),
            codes);
        final before = (await all()).single;
        final data =
            await loadWorkbookData(db, WorkbookOptions(arabic: arabic));
        final sheets = readSheets(buildWorkbook(data).bytes);
        final s = sheets[bestSheetIndex(sheets)];
        expect(s.name, arabic ? 'العملاء' : 'Customers');
        final p = _plan(s, lookups: look);
        expect(p.missingLookups, isEmpty);
        await db.delete(db.customers).go();
        await run(p);
        final after = (await all()).single;
        expect(
          after.copyWith(
            id: before.id,
            createdAt: before.createdAt,
            updatedAt: before.updatedAt,
            phoneRaw: Value(before.phoneRaw),
            phone2Raw: Value(before.phone2Raw),
            whatsappRaw: Value(before.whatsappRaw),
          ),
          before,
        );
      });
    }

    test('duplicates, shared phones, repeats and rows without a name',
        () async {
      await dao.insert(
          const CustomerDraft(name: 'أحمد علي', phone: '+249912000001'),
          codes);
      await dao.insert(const CustomerDraft(name: 'Sara'), codes);
      final p = _plan(
        _csv('Name,Phone,Email\n'
            'احمد على,0912000001,\n' // same person, other spelling
            'Osman,0912000001,\n' // same phone, other name
            'Sara,0912000002,\n' // the app has Sara without a phone
            'Huda,0912000003,\n'
            'Huda,0912000003,\n' // repeated
            'Huda,0912000004,\n' // same name, other phone
            ',0912000005,\n'
            'Bad,12,\n'
            'NoPhone,,\n'
            ',,\n'
            'Total,,\n'),
        existing: await all(),
      );
      expect(p.rows.map((r) => (r.rowNumber, r.kind)), [
        (2, ImportRowKind.existing),
        (3, ImportRowKind.check),
        (4, ImportRowKind.existing),
        (5, ImportRowKind.ready),
        (6, ImportRowKind.check),
        (7, ImportRowKind.ready),
        (8, ImportRowKind.noName),
        (9, ImportRowKind.ready),
        (10, ImportRowKind.ready),
      ]);
      expect(p.rows[4].duplicateOfRow, 5);
      expect(p.rows[5].warnings, {ImportWarning.sameName});
      expect(p.rows[7].warnings, {ImportWarning.badPhone});
      expect(p.rows[7].draft.phoneRaw, '12');
      expect(p.rows[8].warnings, {ImportWarning.noPhone});
    });

    test('codes: free ones kept, others continue, deleted never reused',
        () async {
      final a = await dao.insert(const CustomerDraft(name: 'Old'), codes);
      await dao.softDelete(a.id); // C-0001
      final p = _plan(_csv('ID,Name\nC-0001,One\nC-0007,Seven\n,Next\n5,Five\n'));
      await run(p);
      final byName = {for (final c in await all()) c.name: c.code};
      expect(byName, {
        'Old': 'C-0001',
        'Seven': 'C-0007',
        'One': 'C-0008',
        'Next': 'C-0009',
        'Five': 'C-0010',
      });
    });

    test('fill blanks never replaces; new lists; undo restores all', () async {
      final old = await dao.insert(
          const CustomerDraft(
              name: 'Ali', phone: '+249912000001', city: 'Kassala'),
          codes);
      final lookBefore = await lookups();
      final s = _csv('Name,Phone,Phone 2,City,Company,Source\n'
          'Ali,0912000001,0123000001,Port Sudan,BAMS,Radio\n'
          'New,0912000002,,,,Billboard\n');
      final p = _plan(s, existing: await all(), lookups: lookBefore);
      expect(p.missingLookups.map((m) => m.label), ['Radio', 'Billboard']);
      final o = await run(p, fill: false);
      expect(o.createdLookupIds, hasLength(1)); // Radio is not needed
      await dao.undoImport(o);
      expect(await all(), [old]);

      final p2 = _plan(s,
          existing: await all(), lookups: lookBefore, create: false);
      final o2 = await run(p2, fill: true);
      final ali = await dao.getById(old.id);
      expect(ali!.city, 'Kassala');
      expect(ali.company, 'BAMS');
      expect(ali.phone2, '+249123000001');
      expect(ali.sourceId, isNull);
      expect(ali.code, old.code);
      expect(o2.before, [old]);
      await dao.undoImport(o2);
      expect(await all(), [old]);
      expect(await lookups(), lookBefore);
    });

    test('several note columns, credit limit, mixed categories', () async {
      final s = _csv('Name;Phone;Category;Credit Limit;Currency;Notes;Fax\n'
          'Ali;0912000001;Generators, solar;1,500;دولار;VIP;555\n'
          'Omer;0912000002;Pumps;abc;;;\n');
      final layout = detectLayout(s).withColumn(6, ImportField.notes);
      final look = await lookups();
      final p = buildImportPlan(s, layout, existing: const [], lookups: look);
      final d = p.rows.first.draft;
      expect(d.notes, 'VIP\nFax: 555');
      expect(d.creditLimit, 1500);
      expect(d.creditCurrency, 'USD');
      final ids = {for (final l in look) l.id: l.code};
      expect(d.productIds.map((i) => ids[i]), ['GENSETS', 'SOLAR']);
      expect(p.missingLookups.single.label, 'Pumps');
      expect(p.rows.last.warnings, {ImportWarning.badCreditLimit});
    });

    test('template: titles, drop-downs, and it reads back empty', () async {
      for (final arabic in [false, true]) {
        final bytes = buildImportTemplate(await lookups(), arabic: arabic);
        final sheet = utf8.decode(readZip(bytes)
            .firstWhere((e) => utf8
                .decode(e.data, allowMalformed: true)
                .contains('<dataValidations count="6"'))
            .data);
        expect(sheet.indexOf('<autoFilter'),
            lessThan(sheet.indexOf('<dataValidations')));
        final sheets = readSheets(bytes);
        final s = sheets[bestSheetIndex(sheets)];
        expect(detectLayout(s).columns, isNot(contains(null)));
        expect(_plan(s).rows, isEmpty);
      }
    });

    test('3,000 customers', () async {
      final b = StringBuffer('Name,Phone,City,Category\n');
      for (var i = 0; i < 3000; i++) {
        b.writeln('Customer $i,09${10000000 + i},Port Sudan,Solar');
      }
      final watch = Stopwatch()..start();
      final p = _plan(_csv('$b'), lookups: await lookups());
      await run(p);
      expect(await all(), hasLength(3000));
      expect((await all()).map((c) => c.code).toSet(), hasLength(3000));
      expect(watch.elapsed, lessThan(const Duration(seconds: 15)));
    });
  });
}
