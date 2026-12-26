import '../../core/clock.dart';
import '../../core/ids.dart';
import '../../core/phone.dart';
import '../../core/reminders.dart' show currencies, parseAmount;
import '../../data/daos/customers_dao.dart';
import '../../data/daos/lookups_dao.dart';
import '../../data/db/database.dart';
import 'sheet_reader.dart';

/// Customer fields a file column can be matched to.
enum ImportField {
  name,
  phone,
  phone2,
  whatsapp,
  company,
  contactPerson,
  jobTitle,
  nameAlt,
  city,
  state,
  address,
  email,
  category,
  productInterest,
  source,
  customerClass,
  customerType,
  status,
  accountManager,
  dateAdded,
  code,
  commercialRegNo,
  taxNo,
  creditLimit,
  creditLimitSdg,
  creditLimitUsd,
  currency,
  paymentTerms,
  notes,
}

/// Header names, English and Arabic. Compared after [matchKey], so case,
/// spaces, punctuation and Arabic spelling variants do not matter.
const Map<ImportField, List<String>> _headerNames = {
  ImportField.name: [
    'Customer Name', 'Name', 'Customer', 'Client', 'Client Name', 'Full Name',
    'Display Name', 'اسم العميل', 'الاسم', 'اسم', 'العميل', 'اسم الزبون',
    'الزبون', 'الاسم الكامل', 'العملاء', //
  ],
  ImportField.phone: [
    'Phone', 'Phone No', 'Phone Number', 'Phone 1', 'Mobile', 'Mobile No',
    'Mobile Number', 'Mobile 1', 'Tel', 'Telephone', 'Cell', 'Contact No',
    'Contact Number', 'الهاتف', 'هاتف', 'رقم الهاتف', 'هاتف 1', 'الجوال',
    'جوال', 'رقم الجوال', 'الموبايل', 'موبايل', 'رقم الموبايل', 'تلفون',
    'التلفون', 'رقم التلفون', 'رقم التواصل', //
  ],
  ImportField.phone2: [
    'Phone 2', 'Mobile 2', 'Second Phone', 'Other Phone', 'Alternative Phone',
    'هاتف 2', 'موبايل 2', 'تلفون 2', 'هاتف آخر', 'رقم آخر', 'الهاتف الثاني', //
  ],
  ImportField.whatsapp: [
    'WhatsApp', 'WhatsApp No', 'WhatsApp Number', 'واتساب', 'واتس',
    'الواتساب', 'رقم الواتساب', 'واتس اب', //
  ],
  ImportField.company: [
    'Company', 'Company Name', 'Organization', 'Organisation', 'Business',
    'الشركة', 'شركة', 'اسم الشركة', 'المؤسسة', 'الجهة', //
  ],
  ImportField.contactPerson: [
    'Contact Person', 'Contact Name', 'Contact', 'الشخص المسؤول',
    'جهة الاتصال', 'اسم المسؤول', 'المسؤول', //
  ],
  ImportField.jobTitle: [
    'Job Title', 'Position', 'Title', 'المسمى الوظيفي', 'الوظيفة', 'المنصب', //
  ],
  ImportField.nameAlt: [
    'Name (other language)', 'Arabic Name', 'Name Arabic', 'Name in Arabic',
    'English Name', 'Name English', 'الاسم باللغة الأخرى', 'الاسم بالعربي',
    'الاسم بالعربية', 'الاسم بالإنجليزي', 'الاسم بالإنجليزية', //
  ],
  ImportField.city: ['City', 'Town', 'Location', 'المدينة', 'مدينة', 'الموقع'],
  ImportField.state: ['State', 'Region', 'الولاية', 'ولاية', 'المنطقة'],
  ImportField.address: ['Address', 'Street', 'العنوان', 'عنوان'],
  ImportField.email: [
    'Email', 'E-mail', 'Email Address', 'Mail', 'البريد الإلكتروني',
    'البريد', 'الإيميل', 'ايميل', //
  ],
  ImportField.category: [
    'Category', 'Product Category', 'الفئة', 'فئة', 'القسم', //
  ],
  ImportField.productInterest: [
    'Product Interest', 'Interest', 'Interested In', 'Product', 'Products',
    'المنتجات المهتم بها', 'المنتج', 'المنتجات', 'مهتم بـ', //
  ],
  ImportField.source: ['Source', 'Lead Source', 'المصدر', 'مصدر'],
  ImportField.customerClass: [
    'Class', 'Customer Class', 'Grade', 'Rank', 'التصنيف', 'تصنيف العميل', //
  ],
  ImportField.customerType: [
    'Customer Type', 'Type', 'Client Type', 'نوع العميل', 'النوع', //
  ],
  ImportField.status: ['Status', 'Customer Status', 'الحالة', 'حالة العميل'],
  ImportField.accountManager: [
    'Account Manager', 'Sales Person', 'Salesman', 'Sales Rep', 'Assigned To',
    'مسؤول الحساب', 'مندوب المبيعات', 'المندوب', //
  ],
  ImportField.dateAdded: [
    'Date Added', 'Date', 'Created', 'Registration Date', 'تاريخ الإضافة',
    'التاريخ', 'تاريخ التسجيل', //
  ],
  ImportField.code: [
    'Customer ID', 'Customer Code', 'Customer No', 'ID', 'Code',
    'رقم العميل', 'كود العميل', 'رمز العميل', 'الكود', 'الرمز', //
  ],
  ImportField.commercialRegNo: [
    'Commercial Reg. No.', 'Commercial Registration', 'CR No',
    'رقم السجل التجاري', 'السجل التجاري', //
  ],
  ImportField.taxNo: [
    'Tax No.', 'Tax Number', 'TIN', 'VAT No', 'الرقم الضريبي', //
  ],
  ImportField.creditLimit: [
    'Credit Limit', 'Credit Limit (other)', 'حد الائتمان',
    'حد الائتمان (عملة أخرى)', //
  ],
  ImportField.creditLimitSdg: [
    'Credit Limit (SDG)', 'حد الائتمان (جنيه)', //
  ],
  ImportField.creditLimitUsd: [
    'Credit Limit (USD)', 'حد الائتمان (دولار)', //
  ],
  ImportField.currency: [
    'Currency', 'Other Currency', 'العملة', 'العملة الأخرى', //
  ],
  ImportField.paymentTerms: ['Payment Terms', 'Terms', 'شروط الدفع'],
  ImportField.notes: [
    'Notes', 'Note', 'Remarks', 'Remark', 'Comments', 'Comment', 'ملاحظات',
    'ملاحظة', 'الملاحظات', 'تعليق', //
  ],
};

final _arabicLetter = RegExp('[\u0621-\u064A]');

/// Name of [f] for the column list: its first title in the language.
String importFieldLabel(ImportField f, {required bool arabic}) =>
    _headerNames[f]!.firstWhere((n) => _arabicLetter.hasMatch(n) == arabic);

/// Words that identify a longer header ("Mobile number of customer"), tried
/// in this order after the exact names.
const List<(ImportField, List<String>)> _headerWords = [
  (ImportField.whatsapp, ['whatsapp', 'واتس']),
  (ImportField.email, ['email', 'ايميل', 'بريدالكتروني']),
  (
    ImportField.phone,
    ['phone', 'mobile', 'هاتف', 'تلفون', 'موبايل', 'جوال'],
  ),
  (ImportField.company, ['company', 'شركه']),
  (ImportField.address, ['address', 'عنوان']),
  (ImportField.city, ['city', 'مدينه']),
  (ImportField.name, ['customername', 'clientname', 'اسمالعميل', 'اسمالزبون']),
  (ImportField.notes, ['notes', 'remarks', 'ملاحظات']),
];

final _marks = RegExp('[\u0640\u064B-\u065F\u0670]');
final _notWord = RegExp(r'[^\p{L}\p{N}]', unicode: true);
final _letter = RegExp(r'\p{L}', unicode: true);

/// Comparison key: lower case, letters and digits only, Arabic letter
/// variants (أ إ آ ا, ة ه, ى ي) treated as the same.
String matchKey(String s) {
  final b = StringBuffer();
  for (final r in s.toLowerCase().replaceAll(_marks, '').runes) {
    b.writeCharCode(switch (r) {
      0x0623 || 0x0625 || 0x0622 || 0x0671 => 0x0627,
      0x0629 => 0x0647,
      0x0649 => 0x064A,
      >= 0x0660 && <= 0x0669 => r - 0x0660 + 0x30,
      >= 0x06F0 && <= 0x06F9 => r - 0x06F0 + 0x30,
      _ => r,
    });
  }
  return b.toString().replaceAll(_notWord, '');
}

final Map<String, ImportField> _headerIndex = {
  for (final e in _headerNames.entries)
    for (final n in e.value) matchKey(n): e.key,
};

/// Columns of the app's own export that are calculated or belong to the
/// product catalog, so they are never taken for a customer field.
final Set<String> _notImported = {
  for (final n in [
    'Total Contacts', 'Last Contact', 'Next Follow-up',
    'Interested in (products)', 'Owns (products)', 'عدد الاتصالات',
    'آخر اتصال', 'المتابعة القادمة', 'مهتم بـ (منتجات)',
    'يمتلك (منتجات)', //
  ])
    matchKey(n),
};

/// The field a header names, or null. [exact] is false when only a word in
/// a longer header matched.
(ImportField, bool exact)? fieldForHeader(String header) {
  final key = matchKey(header);
  if (key.isEmpty || header.length > 60 || _notImported.contains(key)) {
    return null;
  }
  final exact = _headerIndex[key];
  if (exact != null) return (exact, true);
  // Bilingual headers: "Customer Name / اسم العميل".
  for (final part in header.split(RegExp(r'[/\n|()\-–]'))) {
    final f = _headerIndex[matchKey(part)];
    if (f != null) return (f, true);
  }
  if (header.length <= 40) {
    for (final (field, words) in _headerWords) {
      if (words.any(key.contains)) return (field, false);
    }
  }
  return null;
}

/// How a sheet is read: which row holds the titles and which field each
/// column goes to (null = not imported).
class ImportLayout {
  const ImportLayout({required this.headerRow, required this.columns});

  /// 0-based row of the titles; -1 when the sheet has none.
  final int headerRow;
  final List<ImportField?> columns;

  bool get hasName =>
      columns.contains(ImportField.name) ||
      columns.contains(ImportField.company) ||
      columns.contains(ImportField.contactPerson);

  int get matched => columns.where((c) => c != null).length;

  /// Column [i] set to [field]. A field is used by one column only, except
  /// notes, which can collect several columns.
  ImportLayout withColumn(int i, ImportField? field) => ImportLayout(
        headerRow: headerRow,
        columns: [
          for (var c = 0; c < columns.length; c++)
            if (c == i)
              field
            else if (field != null &&
                field != ImportField.notes &&
                columns[c] == field)
              null
            else
              columns[c],
        ],
      );
}

int _width(List<List<String>> rows) =>
    rows.fold(0, (w, r) => r.length > w ? r.length : w);

List<ImportField?> _matchRow(List<String> row, int width) {
  final out = List<ImportField?>.filled(width, null);
  final taken = <ImportField>{};
  for (final wantExact in const [true, false]) {
    for (var c = 0; c < row.length; c++) {
      if (out[c] != null) continue;
      final m = fieldForHeader(row[c]);
      if (m == null || m.$2 != wantExact) continue;
      var f = m.$1;
      if (f == ImportField.phone && taken.contains(f)) f = ImportField.phone2;
      if (f != ImportField.notes && !taken.add(f)) continue;
      out[c] = f;
    }
  }
  return out;
}

/// Finds the title row (in the first 20 rows) and matches its columns. A
/// sheet without titles is matched by content: phone numbers, then names.
ImportLayout detectLayout(RawSheet sheet) {
  final rows = sheet.rows;
  final width = _width(rows);
  var best = const ImportLayout(headerRow: -1, columns: []);
  var bestScore = 0;
  for (var r = 0; r < rows.length && r < 20; r++) {
    if (rows[r].isEmpty) continue;
    final cols = _matchRow(rows[r], width);
    final n = cols.where((c) => c != null).length;
    final layout = ImportLayout(headerRow: r, columns: cols);
    // One matching word is enough only for a one-column list; otherwise it
    // may be a title such as "Customers".
    final alone = rows[r].where((c) => c.isNotEmpty).length == 1;
    if (n == 0 || (n == 1 && !(alone && width == 1))) continue;
    final score = n * 2 + (layout.hasName ? 1 : 0);
    if (score > bestScore) {
      best = layout;
      bestScore = score;
    }
  }
  return bestScore > 0
      ? _contactIsPhone(rows, best)
      : _layoutByContent(rows, width);
}

/// A "Contact" column often holds the phone number, not a person.
ImportLayout _contactIsPhone(List<List<String>> rows, ImportLayout l) {
  final c = l.columns.indexOf(ImportField.contactPerson);
  if (c < 0 || l.columns.contains(ImportField.phone)) return l;
  final values = [
    for (final r in rows.skip(l.headerRow + 1).take(50))
      if (c < r.length && r[c].isNotEmpty) r[c],
  ];
  final phones = values.where((v) => splitPhones(v).isNotEmpty).length;
  return phones * 2 > values.length ? l.withColumn(c, ImportField.phone) : l;
}

ImportLayout _layoutByContent(List<List<String>> rows, int width) {
  final cols = List<ImportField?>.filled(width, null);
  final sample = rows.where((r) => r.isNotEmpty).take(50).toList();
  for (var c = 0; c < width; c++) {
    final values = [
      for (final r in sample)
        if (c < r.length && r[c].isNotEmpty) r[c],
    ];
    if (values.isEmpty) continue;
    final phones = values.where((v) => splitPhones(v).isNotEmpty).length;
    final texts = values.where((v) => _letter.hasMatch(v)).length;
    if (phones / values.length >= 0.5) {
      if (!cols.contains(ImportField.phone)) {
        cols[c] = ImportField.phone;
      } else if (!cols.contains(ImportField.phone2)) {
        cols[c] = ImportField.phone2;
      }
    } else if (texts / values.length >= 0.5 &&
        !cols.contains(ImportField.name)) {
      cols[c] = ImportField.name;
    }
  }
  return ImportLayout(headerRow: -1, columns: cols);
}

/// Index of the sheet that looks most like a customers list.
int bestSheetIndex(List<RawSheet> sheets) {
  var best = 0;
  var bestScore = -1;
  for (var i = 0; i < sheets.length; i++) {
    final l = detectLayout(sheets[i]);
    final score = (l.headerRow >= 0 ? l.matched * 2 : 0) + (l.hasName ? 1 : 0);
    if (score > bestScore) {
      best = i;
      bestScore = score;
    }
  }
  return best;
}

// ---- Values ----

const _blankWords = {'na', 'none', 'null', 'nil', 'لايوجد'};

/// '' for cells such as `-`, `N/A`, `لا يوجد`.
String importValue(String raw) {
  final key = matchKey(raw);
  return key.isEmpty && !raw.contains('+') || _blankWords.contains(key)
      ? ''
      : raw.trim();
}

/// Every valid number in a phone cell ("0912345678 / 0123456789"), with the
/// text it was written as.
List<(String raw, String normalized)> splitPhones(String cell) {
  final whole = normalizePhone(cell);
  if (whole.normalized != null) return [(cell.trim(), whole.normalized!)];
  List<(String, String)> parts(RegExp by) {
    final out = <(String, String)>[];
    for (final p in cell.split(by)) {
      final n = normalizePhone(p).normalized;
      if (n != null && !out.any((e) => e.$2 == n)) out.add((p.trim(), n));
    }
    return out;
  }

  final found = parts(RegExp(r'[/\\,;،؛|\n&]| - |\bor\b|\band\b'));
  return found.isNotEmpty ? found : parts(RegExp(r'\s+'));
}

final _dmy = RegExp(r'^(\d{1,4})\s*[/\-.]\s*(\d{1,2})\s*[/\-.]\s*(\d{1,4})');

/// Date cell → `YYYY-MM-DD`: ISO, day/month/year text (the Sudanese order;
/// month/day only when the day could not be a month), or an Excel day
/// number. Null when unreadable.
String? parseImportDate(String raw) {
  final b = StringBuffer();
  for (final r in raw.trim().runes) {
    b.writeCharCode(r >= 0x0660 && r <= 0x0669
        ? r - 0x0660 + 0x30
        : r >= 0x06F0 && r <= 0x06F9
            ? r - 0x06F0 + 0x30
            : r);
  }
  final s = b.toString();
  final m = _dmy.firstMatch(s);
  if (m == null) {
    final n = double.tryParse(s);
    return n == null ? null : excelSerialToIso(n);
  }
  int y, mo, d;
  if (m[1]!.length == 4) {
    (y, mo, d) = (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  } else {
    (d, mo, y) = (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    if (y < 100) y += 2000;
    if (mo > 12 && d <= 12) (d, mo) = (mo, d);
  }
  if (y < 1950 || y > 2100 || mo < 1 || mo > 12 || d < 1) return null;
  final date = DateTime.utc(y, mo, d);
  return date.month == mo ? isoDate(date) : null;
}

/// Other common words for the seeded list items (lookup code → names).
const Map<String, Map<String, List<String>>> _lookupWords = {
  LookupTypes.category: {
    'GENSETS': ['genset', 'generator', 'generators', 'مولد', 'المولدات',
        'مولدات كهربائية'],
    'SOLAR': ['solar energy', 'solar system', 'solar systems', 'شمسي',
        'شمسية', 'الطاقة الشمسية'],
    'TRACTORS': ['tractor', 'جرار', 'تراكتور', 'تراكتورات'],
    'SPARE_PARTS': ['spare part', 'spares', 'parts', 'اسبيرات', 'سبيرات',
        'قطع الغيار'],
    'SERVICE': ['services', 'maintenance', 'صيانة', 'خدمة'],
  },
  LookupTypes.customerClass: {
    'A': ['أ', 'فئة أ'],
    'B': ['ب', 'فئة ب'],
    'C': ['ج', 'فئة ج'],
  },
  LookupTypes.customerType: {
    'INDIVIDUAL': ['person', 'personal', 'أفراد', 'شخص'],
    'COMPANY': ['companies', 'corporate', 'شركات'],
    'GOVERNMENT': ['govt', 'gov', 'حكومي', 'حكومة', 'حكومية'],
    'DEALER': ['reseller', 'distributor', 'وكيل', 'موزع', 'تاجر'],
  },
  LookupTypes.customerStatus: {
    'LEAD': ['lead', 'new', 'potential', 'محتمل', 'جديد'],
    'CLOSING': ['closing'],
    'ACTIVE': ['active', 'regular', 'نشط', 'دائم'],
  },
};

class _LookupMatcher {
  _LookupMatcher(List<Lookup> lookups, this.createMissing) {
    for (final l in lookups) {
      if (l.deletedAt != null) continue;
      final byKey = _ids.putIfAbsent(l.type, () => {});
      for (final n in [
        l.labelEn,
        l.labelAr,
        l.code,
        ...?_lookupWords[l.type]?[l.code],
      ]) {
        byKey.putIfAbsent(matchKey(n), () => l.id);
      }
    }
  }

  final bool createMissing;
  final _ids = <String, Map<String, String>>{};

  /// Values with no list item, in the order found.
  final missing = <String, NewLookup>{};

  String? _find(String type, String value) => _ids[type]?[matchKey(value)];

  String? one(String type, String value) {
    if (value.isEmpty) return null;
    final id = _find(type, value);
    if (id != null) return id;
    final n = missing.putIfAbsent('$type/${matchKey(value)}',
        () => NewLookup(id: newId(), type: type, label: value));
    return createMissing ? n.id : null;
  }

  /// "Gensets, Solar" → both ids.
  List<String> many(String type, String value) {
    if (value.isEmpty) return const [];
    final whole = _find(type, value);
    if (whole != null) return [whole];
    return [
      for (final p in value.split(RegExp(r'[,،;؛/\n+&]')))
        if (importValue(p).isNotEmpty) ?one(type, p.trim()),
    ];
  }
}

// ---- Plan ----

enum ImportRowKind {
  /// New customer.
  ready,

  /// Already in the app (same person).
  existing,

  /// Same phone as another customer or row, but another name; or the same
  /// customer twice in the file. Not added unless the user ticks it.
  check,

  /// No name, company or contact person.
  noName,
}

enum ImportWarning { badPhone, noPhone, badDate, badCreditLimit, sameName }

class ImportRow {
  const ImportRow({
    required this.rowNumber,
    required this.kind,
    required this.draft,
    this.code,
    this.warnings = const {},
    this.match,
    this.duplicateOfRow,
  });

  /// Row number as shown in Excel.
  final int rowNumber;
  final ImportRowKind kind;
  final CustomerDraft draft;
  final String? code;
  final Set<ImportWarning> warnings;

  /// The customer in the app this row matches.
  final Customer? match;

  /// The earlier row of the file this row repeats.
  final int? duplicateOfRow;

  bool get canAdd =>
      kind == ImportRowKind.ready || kind == ImportRowKind.check;
}

class ImportPlan {
  const ImportPlan({required this.rows, required this.missingLookups});
  final List<ImportRow> rows;

  /// List values in the file the app does not have.
  final List<NewLookup> missingLookups;

  int count(ImportRowKind k) => rows.where((r) => r.kind == k).length;
}

final _codePattern = RegExp(r'^[A-Za-z]{1,6}-?\d{1,8}$');
const _totalWords = {'total', 'grandtotal', 'الاجمالي', 'المجموع', 'اجمالي'};

/// Turns the rows of [sheet] into customers and compares them with
/// [existing] (deleted customers excluded).
ImportPlan buildImportPlan(
  RawSheet sheet,
  ImportLayout layout, {
  required List<Customer> existing,
  required List<Lookup> lookups,
  bool createMissingLookups = true,
  String defaultCurrency = 'SDG',
  String defaultAccountManager = '',
}) {
  final matcher = _LookupMatcher(lookups, createMissingLookups);
  final byPhone = <String, Customer>{};
  final byName = <String, List<Customer>>{};
  final byCode = <String, Customer>{};
  for (final c in existing) {
    for (final p in [?c.phone, ?c.phone2, ?c.whatsapp]) {
      byPhone.putIfAbsent(p, () => c);
    }
    for (final n in {matchKey(c.name), matchKey(c.nameAlt ?? '')}) {
      if (n.isNotEmpty) (byName[n] ??= []).add(c);
    }
    byCode[c.code.toUpperCase()] = c;
  }
  final headers = layout.headerRow < 0
      ? const <String>[]
      : sheet.rows[layout.headerRow];
  final hasManagerColumn = layout.columns.contains(ImportField.accountManager);
  final filePhones = <String, (int, String)>{};
  final fileNames = <String, int>{};
  final out = <ImportRow>[];

  for (var r = layout.headerRow + 1; r < sheet.rows.length; r++) {
    final row = sheet.rows[r];
    final v = <ImportField, String>{};
    final notes = <String>[];
    final noteColumns =
        layout.columns.where((c) => c == ImportField.notes).length;
    for (var c = 0; c < layout.columns.length && c < row.length; c++) {
      final field = layout.columns[c];
      final value = importValue(row[c]);
      if (field == null || value.isEmpty) continue;
      if (field == ImportField.notes) {
        // With several note columns, say which one each text came from.
        final title = c < headers.length ? headers[c] : '';
        final plain = noteColumns == 1 ||
            title.isEmpty ||
            fieldForHeader(title)?.$1 == ImportField.notes;
        notes.add(plain ? value : '$title: $value');
      } else {
        v[field] = value;
      }
    }
    // Prepared rows that hold only an ID or a status are still empty rows.
    const identity = [
      ImportField.name,
      ImportField.company,
      ImportField.contactPerson,
      ImportField.phone,
      ImportField.phone2,
      ImportField.whatsapp,
      ImportField.email,
    ];
    if (!identity.any(v.containsKey)) continue;
    String get(ImportField f) => v[f] ?? '';

    final name = [
      get(ImportField.name),
      get(ImportField.company),
      get(ImportField.contactPerson),
    ].firstWhere((s) => s.isNotEmpty, orElse: () => '');
    if (_totalWords.contains(matchKey(name)) &&
        !v.containsKey(ImportField.phone)) {
      continue;
    }

    final warnings = <ImportWarning>{};
    // Phones: keep an unreadable number as typed so it can be fixed later.
    String? phone, phoneRaw, phone2, phone2Raw, whatsapp, whatsappRaw;
    final first = splitPhones(get(ImportField.phone));
    final second = splitPhones(get(ImportField.phone2));
    if (get(ImportField.phone).isNotEmpty && first.isEmpty) {
      warnings.add(ImportWarning.badPhone);
      phoneRaw = get(ImportField.phone);
    }
    if (get(ImportField.phone2).isNotEmpty && second.isEmpty) {
      warnings.add(ImportWarning.badPhone);
      phone2Raw = get(ImportField.phone2);
    }
    final numbers = [...first];
    for (final n in second) {
      if (!numbers.any((e) => e.$2 == n.$2)) numbers.add(n);
    }
    if (numbers.isNotEmpty && phoneRaw == null) {
      (phoneRaw, phone) = numbers.removeAt(0);
    }
    if (numbers.isNotEmpty && phone2Raw == null) {
      (phone2Raw, phone2) = numbers.removeAt(0);
    }
    for (final n in numbers) {
      notes.add(n.$1); // third number and more
    }
    final wa = splitPhones(get(ImportField.whatsapp));
    if (wa.isNotEmpty) {
      (whatsappRaw, whatsapp) = wa.first;
    } else if (get(ImportField.whatsapp).isNotEmpty) {
      warnings.add(ImportWarning.badPhone);
      whatsappRaw = get(ImportField.whatsapp);
    }
    final phones = {?phone, ?phone2, ?whatsapp};
    if (phones.isEmpty && !warnings.contains(ImportWarning.badPhone)) {
      warnings.add(ImportWarning.noPhone);
    }

    String? dateAdded;
    if (get(ImportField.dateAdded).isNotEmpty) {
      dateAdded = parseImportDate(get(ImportField.dateAdded));
      if (dateAdded == null) warnings.add(ImportWarning.badDate);
    }

    double? credit;
    String? currency;
    for (final (f, cur) in [
      (ImportField.creditLimit, get(ImportField.currency)),
      (ImportField.creditLimitSdg, 'SDG'),
      (ImportField.creditLimitUsd, 'USD'),
    ]) {
      if (get(f).isEmpty || credit != null) continue;
      credit = parseAmount(get(f));
      // parseAmount gives NaN for text it cannot read.
      if (credit == null || credit.isNaN) {
        credit = null;
        warnings.add(ImportWarning.badCreditLimit);
      } else {
        currency = _currency(cur) ?? defaultCurrency;
      }
    }

    final categories =
        matcher.many(LookupTypes.category, get(ImportField.category));
    final interests =
        matcher.many(LookupTypes.category, get(ImportField.productInterest));
    final products = {...categories, ...interests}.toList();

    final rawCode = get(ImportField.code).toUpperCase();
    final code = _codePattern.hasMatch(rawCode) ? rawCode : null;
    final nameKey = matchKey(name);
    final altKey = matchKey(get(ImportField.nameAlt));

    // Compare with the app, then with the rows above.
    bool sameName(Customer c) {
      final keys = {matchKey(c.name), matchKey(c.nameAlt ?? '')}..remove('');
      return keys.contains(nameKey) ||
          (altKey.isNotEmpty && keys.contains(altKey));
    }

    var kind = ImportRowKind.ready;
    Customer? match;
    int? duplicateOf;
    if (nameKey.isEmpty) {
      kind = ImportRowKind.noName;
    } else {
      final owners = [for (final p in phones) ?byPhone[p]];
      final sameNames = byName[nameKey] ?? const <Customer>[];
      match = owners.where(sameName).firstOrNull;
      if (match == null && code != null) {
        final c = byCode[code];
        if (c != null && sameName(c)) match = c;
      }
      match ??= sameNames
          .where((c) =>
              phones.isEmpty ||
              (c.phone == null && c.phone2 == null && c.whatsapp == null))
          .firstOrNull;
      if (match != null) {
        kind = ImportRowKind.existing;
      } else if (owners.isNotEmpty) {
        kind = ImportRowKind.check;
        match = owners.first;
      } else {
        final earlier = [for (final p in phones) ?filePhones[p]];
        if (earlier.isNotEmpty) {
          kind = ImportRowKind.check;
          duplicateOf = earlier.first.$1;
        } else if (phones.isEmpty && fileNames.containsKey(nameKey)) {
          kind = ImportRowKind.check;
          duplicateOf = fileNames[nameKey];
        } else if (sameNames.isNotEmpty || fileNames.containsKey(nameKey)) {
          warnings.add(ImportWarning.sameName);
        }
      }
      for (final p in phones) {
        filePhones.putIfAbsent(p, () => (r + 1, nameKey));
      }
      fileNames.putIfAbsent(nameKey, () => r + 1);
    }

    out.add(ImportRow(
      rowNumber: r + 1,
      kind: kind,
      code: code,
      warnings: warnings,
      match: match,
      duplicateOfRow: duplicateOf,
      draft: CustomerDraft(
        name: name,
        phone: phone,
        phoneRaw: phoneRaw,
        phone2: phone2,
        phone2Raw: phone2Raw,
        whatsapp: whatsapp,
        whatsappRaw: whatsappRaw,
        company: v[ImportField.company],
        contactPerson: v[ImportField.contactPerson],
        jobTitle: v[ImportField.jobTitle],
        nameAlt: v[ImportField.nameAlt],
        city: v[ImportField.city],
        state: v[ImportField.state],
        address: v[ImportField.address],
        email: v[ImportField.email],
        categoryId: products.isEmpty ? null : products.first,
        productIds: products,
        sourceId: matcher.one(LookupTypes.source, get(ImportField.source)),
        classId: matcher.one(
            LookupTypes.customerClass, get(ImportField.customerClass)),
        typeId: matcher.one(
            LookupTypes.customerType, get(ImportField.customerType)),
        statusId:
            matcher.one(LookupTypes.customerStatus, get(ImportField.status)),
        dateAdded: dateAdded,
        accountManager: v[ImportField.accountManager] ??
            (hasManagerColumn || kind == ImportRowKind.existing
                ? null
                : defaultAccountManager),
        commercialRegNo: v[ImportField.commercialRegNo],
        taxNo: v[ImportField.taxNo],
        creditLimit: credit,
        creditCurrency: currency,
        paymentTerms: v[ImportField.paymentTerms],
        notes: notes.isEmpty ? null : notes.join('\n'),
      ),
    ));
  }
  return ImportPlan(
      rows: out, missingLookups: matcher.missing.values.toList());
}

String? _currency(String s) {
  final up = s.trim().toUpperCase();
  if (currencies.contains(up)) return up;
  final key = matchKey(s);
  if (key == 'usdollar' || key.contains('دولار') || s.trim() == r'$') {
    return 'USD';
  }
  if (key.contains('جنيهسوداني') || key == 'جنيه') return 'SDG';
  return null;
}

/// The new list items that the chosen customers use.
List<NewLookup> usedLookups(
    List<NewLookup> missing, Iterable<CustomerDraft> drafts) {
  final ids = <String>{};
  for (final d in drafts) {
    ids.addAll([?d.sourceId, ?d.classId, ?d.typeId, ?d.statusId]);
    ids.addAll([?d.categoryId, ...d.productIds]);
  }
  return [
    for (final n in missing)
      if (ids.contains(n.id)) n,
  ];
}
