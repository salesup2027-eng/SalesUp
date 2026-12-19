import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;

import '../../core/clock.dart';
import '../../data/daos/customers_dao.dart';
import '../../data/daos/products_dao.dart';
import '../../data/daos/reminders_dao.dart';
import '../../data/db/database.dart';
import 'xlsx_polish.dart';

/// Column headers (English, Arabic). Columns A–M follow the Customers sheet
/// of "Customer Follow-Up System.xlsx"; the registration columns follow.
const List<(String, String)> customerHeaders = [
  ('Customer ID', 'رقم العميل'),
  ('Customer Name', 'اسم العميل'),
  ('Phone', 'الهاتف'),
  ('Company', 'الشركة'),
  ('City', 'المدينة'),
  ('Category', 'الفئة'),
  ('Source', 'المصدر'),
  ('Date Added', 'تاريخ الإضافة'),
  ('Account Manager', 'مسؤول الحساب'),
  ('Total Contacts', 'عدد الاتصالات'),
  ('Last Contact', 'آخر اتصال'),
  ('Next Follow-up', 'المتابعة القادمة'),
  ('Notes', 'ملاحظات'),
  ('Name (other language)', 'الاسم باللغة الأخرى'),
  ('Contact Person', 'الشخص المسؤول'),
  ('Job Title', 'المسمى الوظيفي'),
  ('Phone 2', 'هاتف 2'),
  ('WhatsApp', 'واتساب'),
  ('Email', 'البريد الإلكتروني'),
  ('State', 'الولاية'),
  ('Address', 'العنوان'),
  ('Class', 'التصنيف'),
  ('Customer Type', 'نوع العميل'),
  ('Status', 'الحالة'),
  ('Product Interest', 'المنتجات المهتم بها'),
  ('Commercial Reg. No.', 'رقم السجل التجاري'),
  ('Tax No.', 'الرقم الضريبي'),
  ('Credit Limit', 'حد الائتمان'),
  ('Currency', 'العملة'),
  ('Payment Terms', 'شروط الدفع'),
];

const List<(String, String)> reminderHeaders = [
  ('No.', 'الرقم'),
  ('Type', 'النوع'),
  ('Customer ID', 'رقم العميل'),
  ('Customer Name', 'اسم العميل'),
  ('Phone', 'الهاتف'),
  ('Date', 'التاريخ'),
  ('Time', 'الوقت'),
  ('Subject', 'الموضوع'),
  ('Location', 'المكان'),
  ('Amount', 'المبلغ'),
  ('Currency', 'العملة'),
  ('Repeat', 'التكرار'),
  ('Status', 'الحالة'),
  ('Notes', 'ملاحظات'),
];

const List<(String, String)> productHeaders = [
  ('Product Code', 'رمز المنتج'),
  ('Product Name', 'اسم المنتج'),
  ('Name (other language)', 'الاسم باللغة الأخرى'),
  ('Category', 'الفئة'),
  ('Brand', 'الماركة'),
  ('Model', 'الموديل'),
  ('Price (SDG)', 'السعر (جنيه سوداني)'),
  ('Price (USD)', 'السعر (دولار)'),
  ('Stock on Hand', 'الكمية في المخزون'),
  ('Offered for Sale', 'متاح للبيع'),
  ('Interested Customers', 'العملاء المهتمون'),
  ('Units Owned by Customers', 'الوحدات لدى العملاء'),
  ('Notes', 'ملاحظات'),
];

const (String, String) _yes = ('Yes', 'نعم');
const (String, String) _no = ('No', 'لا');

const Map<String, (String, String)> _kindNames = {
  'MEETING': ('Meeting', 'اجتماع'),
  'PAYMENT': ('Payment due', 'دفعة مستحقة'),
  'CALL': ('Follow-up call', 'مكالمة متابعة'),
};
const Map<String, (String, String)> _repeatNames = {
  'none': ('None', 'بدون'),
  'weekly': ('Weekly', 'أسبوعي'),
  'monthly': ('Monthly', 'شهري'),
};
const Map<String, (String, String)> _statusNames = {
  'open': ('Open', 'مفتوح'),
  'done': ('Done', 'تم'),
};

String _pick((String, String) pair, bool arabic) => arabic ? pair.$2 : pair.$1;

xl.CellValue? _text(String? s) =>
    (s == null || s.isEmpty) ? null : xl.TextCellValue(s);

xl.CellValue? _date(String? iso) {
  if (iso == null || iso.length < 10) return null;
  try {
    final d = parseIsoDate(iso);
    return xl.DateCellValue(year: d.year, month: d.month, day: d.day);
  } on FormatException {
    return xl.TextCellValue(iso);
  }
}

xl.CellValue? _number(double? v) {
  if (v == null) return null;
  return v == v.roundToDouble()
      ? xl.IntCellValue(v.toInt())
      : xl.DoubleCellValue(v);
}

xl.Excel _book(String sheetName, List<(String, String)> headers, bool arabic,
    List<List<xl.CellValue?>> rows) {
  final book = xl.Excel.createExcel();
  final defaultName = book.getDefaultSheet() ?? 'Sheet1';
  book.rename(defaultName, sheetName);
  book.setDefaultSheet(sheetName);
  final sheet = book[sheetName];
  sheet.isRTL = arabic;
  sheet.appendRow([for (final h in headers) xl.TextCellValue(_pick(h, arabic))]);
  final headerStyle = xl.CellStyle(
    bold: true,
    fontColorHex: xl.ExcelColor.white,
    backgroundColorHex: xl.ExcelColor.fromHexString('#0B6E4F'),
  );
  for (var c = 0; c < headers.length; c++) {
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
        .cellStyle = headerStyle;
    sheet.setColumnWidth(c, 18);
  }
  for (final r in rows) {
    sheet.appendRow(r);
  }
  return book;
}

/// Builds the one-sheet file, then adds the frozen header, auto-filter and
/// (Arabic) right-to-left view.
Uint8List _encode(String name, List<(String, String)> headers, bool arabic,
    List<List<xl.CellValue?>> rows) {
  final raw = Uint8List.fromList(_book(name, headers, arabic, rows).encode()!);
  return polishXlsx(raw, [
    SheetPolish(
        name: name, columns: headers.length, rows: rows.length + 1, rtl: arabic),
  ]);
}

/// The customers list as an .xlsx file. [lookups] maps lookup ids to rows
/// (for category, source, class, type, status and product names).
Uint8List buildCustomersXlsx(
  List<CustomerListItem> items, {
  required Map<String, Lookup> lookups,
  required bool arabic,
}) {
  String? name(String? id) {
    final l = id == null ? null : lookups[id];
    return l == null ? null : (arabic ? l.labelAr : l.labelEn);
  }

  final rows = [
    for (final item in items)
      () {
        final c = item.customer;
        final products =
            splitIds(c.productIds).map(name).whereType<String>().join(', ');
        return <xl.CellValue?>[
          _text(c.code),
          _text(c.name),
          _text(c.phone),
          _text(c.company),
          _text(c.city),
          _text(name(c.categoryId)),
          _text(name(c.sourceId)),
          _date(c.dateAdded),
          _text(c.accountManager),
          xl.IntCellValue(item.totalContacts),
          _date(item.lastContact),
          _date(item.nextFollowUp),
          _text(c.notes),
          _text(c.nameAlt),
          _text(c.contactPerson),
          _text(c.jobTitle),
          _text(c.phone2),
          _text(c.whatsapp),
          _text(c.email),
          _text(c.state),
          _text(c.address),
          _text(name(c.classId)),
          _text(name(c.typeId)),
          _text(name(c.statusId)),
          _text(products),
          _text(c.commercialRegNo),
          _text(c.taxNo),
          _number(c.creditLimit),
          _text(c.creditCurrency),
          _text(c.paymentTerms),
        ];
      }(),
  ];
  return _encode(
      arabic ? 'العملاء' : 'Customers', customerHeaders, arabic, rows);
}

/// The reminders list as an .xlsx file.
Uint8List buildRemindersXlsx(List<ReminderListItem> items,
    {required bool arabic}) {
  final rows = [
    for (final item in items)
      () {
        final r = item.reminder;
        return <xl.CellValue?>[
          xl.IntCellValue(r.seq),
          _text(_pick(_kindNames[r.kind] ?? (r.kind, r.kind), arabic)),
          _text(item.customerCode),
          _text(item.customerName),
          _text(item.customerPhone),
          _date(r.dueDate),
          _text(r.dueTime),
          _text(r.title),
          _text(r.location),
          _number(r.amount),
          _text(r.currency),
          _text(_pick(_repeatNames[r.repeat] ?? (r.repeat, r.repeat), arabic)),
          _text(_pick(_statusNames[r.status] ?? (r.status, r.status), arabic)),
          _text(r.notes),
        ];
      }(),
  ];
  return _encode(
      arabic ? 'التذكيرات' : 'Reminders', reminderHeaders, arabic, rows);
}

/// `SalesUp_Customers_2026-12-15.xlsx`
String exportFileName(String what, String todayIsoValue) =>
    'SalesUp_${what}_$todayIsoValue.xlsx';

/// The product list as an .xlsx file.
Uint8List buildProductsXlsx(List<ProductListItem> items,
    {required bool arabic}) {
  final rows = [
    for (final item in items)
      <xl.CellValue?>[
        _text(item.product.code),
        _text(item.product.name),
        _text(item.product.nameAlt),
        _text(arabic ? item.categoryAr : item.categoryEn),
        _text(item.product.brand),
        _text(item.product.model),
        _number(item.product.priceSdg),
        _number(item.product.priceUsd),
        _number(item.product.stockQty),
        xl.TextCellValue(_pick(item.product.active ? _yes : _no, arabic)),
        xl.IntCellValue(item.interestedCount),
        _number(item.ownedCount),
        _text(item.product.notes),
      ],
  ];
  return _encode(arabic ? 'المنتجات' : 'Products', productHeaders, arabic, rows);
}
