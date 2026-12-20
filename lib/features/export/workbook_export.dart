import 'dart:isolate';
import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;

import '../../core/clock.dart';
import '../../core/dates.dart';
import '../../data/daos/customers_dao.dart';
import '../../core/ledger.dart';
import '../../data/daos/interactions_dao.dart';
import '../../data/daos/ledger_dao.dart';
import '../../data/daos/products_dao.dart';
import '../../data/daos/reminders_dao.dart';
import '../../data/db/database.dart';
import 'xlsx_polish.dart';

/// What the user chose on the export sheet.
class WorkbookOptions {
  const WorkbookOptions({
    this.from,
    this.to,
    this.customerId,
    this.statusIds = const {},
    this.classIds = const {},
    this.arabic = false,
  });

  /// Inclusive `YYYY-MM-DD` bounds; null = open (all time).
  final String? from;
  final String? to;

  /// One customer only (null = all).
  final String? customerId;
  final Set<String> statusIds;
  final Set<String> classIds;
  final bool arabic;

  bool get hasCustomerFilter =>
      customerId != null || statusIds.isNotEmpty || classIds.isNotEmpty;

  bool inRange(String? iso) {
    if (iso == null || iso.length < 10) return false;
    final d = iso.substring(0, 10);
    return (from == null || d.compareTo(from!) >= 0) &&
        (to == null || d.compareTo(to!) <= 0);
  }
}

/// A customer ⇄ product link with names, for the Customer Products sheet.
class LinkExportRow {
  const LinkExportRow({
    required this.customerId,
    required this.customerCode,
    required this.customerName,
    required this.productCode,
    required this.productName,
    required this.relation,
    required this.qty,
    this.serialNo,
    this.purchaseDate,
    this.notes,
  });

  final String customerId;
  final String customerCode;
  final String customerName;
  final String productCode;
  final String productName;
  final String relation;
  final double qty;
  final String? serialNo;
  final String? purchaseDate;
  final String? notes;
}

/// Everything the workbook is built from (plain data: it is sent to a
/// background isolate so the phone does not freeze).
class WorkbookData {
  const WorkbookData({
    required this.options,
    required this.today,
    required this.customers,
    required this.interactions,
    required this.reminders,
    required this.products,
    required this.links,
    required this.lookups,
    this.ledger = const [],
    this.weekStart = DateTime.saturday,
    this.weekLength = 7,
  });

  final WorkbookOptions options;

  /// Khartoum business date, `YYYY-MM-DD`.
  final String today;

  /// All customers (deleted excluded); filtered while building.
  final List<CustomerListItem> customers;

  /// All follow-ups of those customers (any date; summaries need them).
  final List<InteractionListItem> interactions;
  final List<ReminderListItem> reminders;
  final List<ProductListItem> products;
  final List<LinkExportRow> links;
  final List<Lookup> lookups;

  /// Every ledger entry (deleted excluded), any date: balances need all.
  final List<LedgerListItem> ledger;
  final int weekStart;
  final int weekLength;
}

/// Sheet names in the workbook, English and Arabic.
abstract final class WorkbookSheets {
  static const customers = ('Customers', 'العملاء');
  static const followUps = ('Follow-Up Log', 'سجل المتابعة');
  static const reminders = ('Reminders', 'التذكيرات');
  static const products = ('Products', 'المنتجات');
  static const customerProducts = ('Customer Products', 'منتجات العملاء');
  static const ledger = ('Ledger', 'دفتر الحسابات');
  static const balances = ('Balances', 'الأرصدة');
  static const daily = ('Daily Summary', 'ملخص يومي');
  static const weekly = ('Weekly Summary', 'ملخص أسبوعي');
  static const monthly = ('Monthly Summary', 'ملخص شهري');
  static const lists = ('Lists', 'القوائم');

  static const all = [
    customers,
    followUps,
    reminders,
    products,
    customerProducts,
    ledger,
    balances,
    daily,
    weekly,
    monthly,
    lists,
  ];
}

/// `SalesUp_Export_2026-12-17_1430.xlsx` (Khartoum time).
String workbookFileName(DateTime khartoumNow) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'SalesUp_Export_${isoDate(khartoumNow)}_'
      '${two(khartoumNow.hour)}${two(khartoumNow.minute)}.xlsx';
}

// ---- Column kinds and sheet writer ----

enum ColKind { text, longText, date, monthDate, integer, number, money, percent }

class Col {
  const Col(this.en, this.ar, [this.kind = ColKind.text]);
  final String en;
  final String ar;
  final ColKind kind;
}

final _dateStyle = xl.CellStyle(
    numberFormat: const xl.CustomDateTimeNumFormat(formatCode: 'dd/mm/yyyy'));
final _monthStyle = xl.CellStyle(
    numberFormat: const xl.CustomDateTimeNumFormat(formatCode: 'mmm yyyy'));
final _moneyStyle = xl.CellStyle(
    numberFormat: const xl.CustomNumericNumFormat(formatCode: '#,##0.00'));
final _numberStyle = xl.CellStyle(
    numberFormat: const xl.CustomNumericNumFormat(formatCode: '#,##0.##'));
final _percentStyle = xl.CellStyle(
    numberFormat: const xl.CustomNumericNumFormat(formatCode: '0%'));
final _headerStyle = xl.CellStyle(
  bold: true,
  fontColorHex: xl.ExcelColor.white,
  backgroundColorHex: xl.ExcelColor.fromHexString('#0B6E4F'),
);

double _width(ColKind k) => switch (k) {
      ColKind.longText => 40,
      ColKind.text => 20,
      ColKind.date || ColKind.monthDate => 13,
      _ => 14,
    };

xl.CellValue? _cell(ColKind kind, Object? v) {
  if (v == null) return null;
  switch (kind) {
    case ColKind.date:
    case ColKind.monthDate:
      final s = v as String;
      if (s.length < 10) return xl.TextCellValue(s);
      try {
        final d = parseIsoDate(s);
        return xl.DateCellValue(year: d.year, month: d.month, day: d.day);
      } on FormatException {
        return xl.TextCellValue(s);
      }
    case ColKind.integer:
      return xl.IntCellValue((v as num).toInt());
    case ColKind.number:
    case ColKind.money:
    case ColKind.percent:
      final n = (v as num).toDouble();
      return kind != ColKind.percent && n == n.roundToDouble()
          ? xl.IntCellValue(n.toInt())
          : xl.DoubleCellValue(n);
    case ColKind.text:
    case ColKind.longText:
      final s = '$v';
      return s.isEmpty ? null : xl.TextCellValue(s);
  }
}

xl.CellStyle? _style(ColKind k) => switch (k) {
      ColKind.date => _dateStyle,
      ColKind.monthDate => _monthStyle,
      ColKind.money => _moneyStyle,
      ColKind.number => _numberStyle,
      ColKind.percent => _percentStyle,
      _ => null,
    };

SheetPolish _writeSheet(xl.Excel book, String name, List<Col> cols,
    List<List<Object?>> rows, bool arabic) {
  final sheet = book[name];
  for (var c = 0; c < cols.length; c++) {
    sheet.updateCell(
      xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0),
      xl.TextCellValue(arabic ? cols[c].ar : cols[c].en),
      cellStyle: _headerStyle,
    );
    sheet.setColumnWidth(c, _width(cols[c].kind));
  }
  for (var r = 0; r < rows.length; r++) {
    final row = rows[r];
    for (var c = 0; c < cols.length && c < row.length; c++) {
      final value = _cell(cols[c].kind, row[c]);
      if (value == null) continue;
      sheet.updateCell(
        xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r + 1),
        value,
        cellStyle: _style(cols[c].kind),
      );
    }
  }
  return SheetPolish(
      name: name, columns: cols.length, rows: rows.length + 1, rtl: arabic);
}

// ---- Columns ----

const ledgerCols = [
  Col('Entry No.', 'رقم القيد'),
  Col('Date', 'التاريخ', ColKind.date),
  Col('Customer ID', 'رقم العميل'),
  Col('Customer Name', 'اسم العميل'),
  Col('Type', 'النوع'),
  Col('Reference', 'المرجع'),
  Col('Debit (SDG)', 'مدين (جنيه)', ColKind.money),
  Col('Credit (SDG)', 'دائن (جنيه)', ColKind.money),
  Col('Debit (USD)', 'مدين (دولار)', ColKind.money),
  Col('Credit (USD)', 'دائن (دولار)', ColKind.money),
  Col('Debit (other)', 'مدين (عملة أخرى)', ColKind.money),
  Col('Credit (other)', 'دائن (عملة أخرى)', ColKind.money),
  Col('Other Currency', 'العملة الأخرى'),
  Col('Due Date', 'تاريخ الاستحقاق', ColKind.date),
  Col('Payment Method', 'طريقة الدفع'),
  Col('Cheque No.', 'رقم الشيك'),
  Col('Cheque Due Date', 'تاريخ استحقاق الشيك', ColKind.date),
  Col('Notes', 'ملاحظات', ColKind.longText),
];

/// One row per customer and currency, as of the export date.
const balanceCols = [
  Col('Customer ID', 'رقم العميل'),
  Col('Customer Name', 'اسم العميل'),
  Col('Currency', 'العملة'),
  Col('Balance', 'الرصيد', ColKind.money),
  Col('Overdue', 'المتأخر', ColKind.money),
  Col('Not due yet', 'غير مستحق بعد', ColKind.money),
  Col('1–30 days late', 'متأخر 1–30 يوماً', ColKind.money),
  Col('31–60 days late', 'متأخر 31–60 يوماً', ColKind.money),
  Col('61–90 days late', 'متأخر 61–90 يوماً', ColKind.money),
  Col('Over 90 days late', 'متأخر أكثر من 90 يوماً', ColKind.money),
];

const _ledgerKindNames = {
  'INVOICE': ('Invoice', 'فاتورة'),
  'PAYMENT': ('Payment', 'دفعة'),
  'CREDIT_NOTE': ('Credit note', 'إشعار دائن'),
  'OPENING': ('Opening balance', 'رصيد افتتاحي'),
};

const customerCols = [
  Col('Customer ID', 'رقم العميل'),
  Col('Customer Name', 'اسم العميل'),
  Col('Phone', 'الهاتف'),
  Col('Company', 'الشركة'),
  Col('City', 'المدينة'),
  Col('Category', 'الفئة'),
  Col('Source', 'المصدر'),
  Col('Date Added', 'تاريخ الإضافة', ColKind.date),
  Col('Account Manager', 'مسؤول الحساب'),
  Col('Total Contacts', 'عدد الاتصالات', ColKind.integer),
  Col('Last Contact', 'آخر اتصال', ColKind.date),
  Col('Next Follow-up', 'المتابعة القادمة', ColKind.date),
  Col('Notes', 'ملاحظات', ColKind.longText),
  Col('Name (other language)', 'الاسم باللغة الأخرى'),
  Col('Contact Person', 'الشخص المسؤول'),
  Col('Job Title', 'المسمى الوظيفي'),
  Col('Phone 2', 'هاتف 2'),
  Col('WhatsApp', 'واتساب'),
  Col('Email', 'البريد الإلكتروني'),
  Col('State', 'الولاية'),
  Col('Address', 'العنوان'),
  Col('Class', 'التصنيف'),
  Col('Customer Type', 'نوع العميل'),
  Col('Status', 'الحالة'),
  Col('Product Interest', 'المنتجات المهتم بها'),
  Col('Interested in (products)', 'مهتم بـ (منتجات)', ColKind.longText),
  Col('Owns (products)', 'يمتلك (منتجات)', ColKind.longText),
  Col('Commercial Reg. No.', 'رقم السجل التجاري'),
  Col('Tax No.', 'الرقم الضريبي'),
  Col('Credit Limit (SDG)', 'حد الائتمان (جنيه)', ColKind.money),
  Col('Credit Limit (USD)', 'حد الائتمان (دولار)', ColKind.money),
  Col('Credit Limit (other)', 'حد الائتمان (عملة أخرى)', ColKind.money),
  Col('Other Currency', 'العملة الأخرى'),
  Col('Payment Terms', 'شروط الدفع'),
];

const followUpCols = [
  Col('Log No.', 'رقم السجل', ColKind.integer),
  Col('Date', 'التاريخ', ColKind.date),
  Col('Time', 'الوقت'),
  Col('Customer ID', 'رقم العميل'),
  Col('Customer Name', 'اسم العميل'),
  Col('Phone', 'الهاتف'),
  Col('Contact Type', 'نوع الاتصال'),
  Col('Subject', 'الموضوع'),
  Col('Conversation', 'المحادثة', ColKind.longText),
  Col('Outcome', 'النتيجة'),
  Col('Status', 'الحالة'),
  Col('Next Action', 'الإجراء التالي', ColKind.longText),
  Col('Next Follow-up', 'المتابعة القادمة', ColKind.date),
  Col('Handled By', 'المسؤول'),
  Col('Voice Notes', 'الملاحظات الصوتية', ColKind.integer),
  Col('Overdue', 'متأخر'),
];

const reminderCols = [
  Col('No.', 'الرقم', ColKind.integer),
  Col('Type', 'النوع'),
  Col('Customer ID', 'رقم العميل'),
  Col('Customer Name', 'اسم العميل'),
  Col('Phone', 'الهاتف'),
  Col('Date', 'التاريخ', ColKind.date),
  Col('Time', 'الوقت'),
  Col('Subject', 'الموضوع'),
  Col('Location', 'المكان'),
  Col('Amount (SDG)', 'المبلغ (جنيه)', ColKind.money),
  Col('Amount (USD)', 'المبلغ (دولار)', ColKind.money),
  Col('Amount (other)', 'المبلغ (عملة أخرى)', ColKind.money),
  Col('Other Currency', 'العملة الأخرى'),
  Col('Repeat', 'التكرار'),
  Col('Status', 'الحالة'),
  Col('Notes', 'ملاحظات', ColKind.longText),
];

const productCols = [
  Col('Product Code', 'رمز المنتج'),
  Col('Product Name', 'اسم المنتج'),
  Col('Name (other language)', 'الاسم باللغة الأخرى'),
  Col('Category', 'الفئة'),
  Col('Brand', 'الماركة'),
  Col('Model', 'الموديل'),
  Col('Price (SDG)', 'السعر (جنيه)', ColKind.money),
  Col('Price (USD)', 'السعر (دولار)', ColKind.money),
  Col('Stock on Hand', 'الكمية في المخزون', ColKind.number),
  Col('Offered for Sale', 'متاح للبيع'),
  Col('Interested Customers', 'العملاء المهتمون', ColKind.integer),
  Col('Units Owned by Customers', 'الوحدات لدى العملاء', ColKind.number),
  Col('Notes', 'ملاحظات', ColKind.longText),
];

const customerProductCols = [
  Col('Customer ID', 'رقم العميل'),
  Col('Customer Name', 'اسم العميل'),
  Col('Product Code', 'رمز المنتج'),
  Col('Product Name', 'اسم المنتج'),
  Col('Relation', 'العلاقة'),
  Col('Quantity', 'الكمية', ColKind.number),
  Col('Serial No.', 'الرقم التسلسلي'),
  Col('Purchase Date', 'تاريخ الشراء', ColKind.date),
  Col('Notes', 'ملاحظات', ColKind.longText),
];

const _metricCols = [
  Col('Total Contacts', 'إجمالي الاتصالات', ColKind.integer),
  Col('Customers Contacted', 'العملاء الذين تم التواصل معهم', ColKind.integer),
  Col('New Customers', 'عملاء جدد', ColKind.integer),
  Col('Follow-ups Due (open)', 'متابعات مستحقة (مفتوحة)', ColKind.integer),
  Col('Quotations Sent', 'عروض أسعار مرسلة', ColKind.integer),
  Col('Orders Confirmed', 'طلبات مؤكدة', ColKind.integer),
  Col('Complaints', 'شكاوى', ColKind.integer),
  Col('Closed', 'مغلقة', ColKind.integer),
];

const dailyCols = [Col('Date', 'التاريخ', ColKind.date), ..._metricCols];
const weeklyCols = [
  Col('Week Start', 'بداية الأسبوع', ColKind.date),
  Col('Week End', 'نهاية الأسبوع', ColKind.date),
  ..._metricCols,
  Col('Quote-to-Order Rate', 'نسبة تحويل العروض إلى طلبات', ColKind.percent),
];
const monthlyCols = [
  Col('Month', 'الشهر', ColKind.monthDate),
  ..._metricCols,
  Col('Quote-to-Order Rate', 'نسبة تحويل العروض إلى طلبات', ColKind.percent),
];

const listCols = [
  Col('List', 'القائمة'),
  Col('Code', 'الرمز'),
  Col('English', 'بالإنجليزية'),
  Col('Arabic', 'بالعربية'),
  Col('Shown', 'ظاهر'),
];

const Map<String, (String, String)> _listNames = {
  'contact_type': ('Contact Type', 'نوع الاتصال'),
  'outcome': ('Outcome', 'النتيجة'),
  'status': ('Follow-up Status', 'حالة المتابعة'),
  'category': ('Product Category', 'فئة المنتج'),
  'source': ('Lead Source', 'مصدر العميل'),
  'customer_class': ('Customer Class', 'تصنيف العميل'),
  'customer_type': ('Customer Type', 'نوع العميل'),
  'customer_status': ('Customer Status', 'حالة العميل'),
  'payment_method': ('Payment Method', 'طريقة الدفع'),
};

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
const Map<String, (String, String)> _reminderStatus = {
  'open': ('Open', 'مفتوح'),
  'done': ('Done', 'تم'),
};
const _yes = ('Yes', 'نعم');
const _no = ('No', 'لا');
const _interest = ('Interested in', 'مهتم بـ');
const _owns = ('Owns', 'يمتلك');

// ---- Summaries ----

/// Counts for one day / week / month.
class PeriodMetrics {
  int contacts = 0;
  final Set<String> customersContacted = {};
  int newCustomers = 0;
  int followUpsDue = 0;
  int quotations = 0;
  int orders = 0;
  int complaints = 0;
  int closed = 0;

  bool get isEmpty =>
      contacts == 0 && newCustomers == 0 && followUpsDue == 0;

  double get quoteToOrder => quotations == 0 ? 0 : orders / quotations;

  List<Object?> values({bool rate = false}) => [
        contacts,
        customersContacted.length,
        newCustomers,
        followUpsDue,
        quotations,
        orders,
        complaints,
        closed,
        if (rate) quoteToOrder,
      ];
}

/// Daily, weekly and monthly metrics (Excel Daily / Weekly / Monthly
/// Report logic) for the selected customers, keyed by period start.
class Summaries {
  Summaries._(this.from, this.to);

  final String from;
  final String to;
  final Map<String, PeriodMetrics> daily = {};
  final Map<String, PeriodMetrics> weekly = {};
  final Map<String, PeriodMetrics> monthly = {};

  static Summaries build({
    required List<InteractionListItem> interactions,
    required List<CustomerListItem> customers,
    required WorkbookOptions options,
    required String today,
    int weekStart = DateTime.saturday,
  }) {
    // Range: the chosen one, or the earliest date in the data .. today.
    var from = options.from;
    var to = options.to ?? today;
    if (from == null) {
      final dates = <String>[
        for (final i in interactions) i.interaction.occurredOn,
        for (final c in customers) ?c.customer.dateAdded,
      ].where((d) => d.length >= 10).map((d) => d.substring(0, 10));
      from = dates.isEmpty ? today : dates.reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
      if (from.compareTo(to) > 0) from = to;
    }
    final s = Summaries._(from, to);

    String weekKey(String d) =>
        isoDate(weekStartFor(parseIsoDate(d), weekStartDay: weekStart));
    String monthKey(String d) => '${d.substring(0, 7)}-01';
    bool inside(String? d) =>
        d != null && d.length >= 10 &&
        d.substring(0, 10).compareTo(s.from) >= 0 &&
        d.substring(0, 10).compareTo(s.to) <= 0;

    void each(String d, void Function(PeriodMetrics m) f) {
      f(s.daily.putIfAbsent(d, PeriodMetrics.new));
      f(s.weekly.putIfAbsent(weekKey(d), PeriodMetrics.new));
      f(s.monthly.putIfAbsent(monthKey(d), PeriodMetrics.new));
    }

    for (final item in interactions) {
      final i = item.interaction;
      final on = i.occurredOn.length >= 10 ? i.occurredOn.substring(0, 10) : null;
      if (inside(on)) {
        each(on!, (m) {
          m.contacts++;
          m.customersContacted.add(i.customerId);
          if (item.outcomeCode == 'QUOTATION_SENT') m.quotations++;
          if (item.outcomeCode == 'ORDER_CONFIRMED') m.orders++;
          if (item.outcomeCode == 'COMPLAINT') m.complaints++;
          if (item.statusCode == 'CLOSED') m.closed++;
        });
      }
      final due = i.nextFollowUp;
      if (inside(due) && item.statusCode != 'CLOSED') {
        each(due!.substring(0, 10), (m) => m.followUpsDue++);
      }
    }
    for (final c in customers) {
      final added = c.customer.dateAdded;
      if (inside(added)) each(added!.substring(0, 10), (m) => m.newCustomers++);
    }
    return s;
  }

  /// Days with any activity, oldest first.
  List<List<Object?>> dailyRows() {
    final keys = daily.keys.toList()..sort();
    return [
      for (final k in keys)
        if (!daily[k]!.isEmpty) [k, ...daily[k]!.values()],
    ];
  }

  /// Every week from the range start to its end, oldest first.
  List<List<Object?>> weeklyRows(int weekStart, int weekLength) {
    final rows = <List<Object?>>[];
    var w = weekStartFor(parseIsoDate(from), weekStartDay: weekStart);
    final end = parseIsoDate(to);
    while (!w.isAfter(end)) {
      final key = isoDate(w);
      final m = weekly[key] ?? PeriodMetrics();
      rows.add([
        key,
        isoDate(w.add(Duration(days: weekLength - 1))),
        ...m.values(rate: true),
      ]);
      w = w.add(const Duration(days: 7));
    }
    return rows;
  }

  /// Every month from the range start to its end, oldest first.
  List<List<Object?>> monthlyRows() {
    final rows = <List<Object?>>[];
    final start = parseIsoDate(from);
    final end = parseIsoDate(to);
    var m = DateTime.utc(start.year, start.month, 1);
    while (!m.isAfter(end)) {
      final key = isoDate(m);
      rows.add([key, ...(monthly[key] ?? PeriodMetrics()).values(rate: true)]);
      m = DateTime.utc(m.year, m.month + 1, 1);
    }
    return rows;
  }
}

// ---- Building ----

/// Row counts per sheet (shown in the export summary and used by tests).
class WorkbookResult {
  const WorkbookResult(this.bytes, this.rowCounts);
  final Uint8List bytes;

  /// English sheet name → data rows (header excluded).
  final Map<String, int> rowCounts;
}

/// Builds the whole workbook. Pure function: safe to run in an isolate.
WorkbookResult buildWorkbook(WorkbookData data) {
  final o = data.options;
  final ar = o.arabic;
  String pick((String, String) p) => ar ? p.$2 : p.$1;
  final lookups = {for (final l in data.lookups) l.id: l};
  String? name(String? id) {
    final l = id == null ? null : lookups[id];
    return l == null ? null : (ar ? l.labelAr : l.labelEn);
  }

  // Customers in scope.
  final customers = [
    for (final c in data.customers)
      if ((o.customerId == null || c.customer.id == o.customerId) &&
          (o.statusIds.isEmpty || o.statusIds.contains(c.customer.statusId)) &&
          (o.classIds.isEmpty || o.classIds.contains(c.customer.classId)))
        c,
  ]..sort((a, b) => a.customer.code.compareTo(b.customer.code));
  final ids = {for (final c in customers) c.customer.id};
  final interactions = [
    for (final i in data.interactions)
      if (ids.contains(i.interaction.customerId)) i,
  ];
  final links = [
    for (final l in data.links)
      if (ids.contains(l.customerId)) l,
  ];
  final interestByCustomer = <String, List<String>>{};
  final ownsByCustomer = <String, List<String>>{};
  for (final l in links) {
    final map = l.relation == ProductRelation.owned
        ? ownsByCustomer
        : interestByCustomer;
    final label = l.qty == 1 ? l.productName : '${l.productName} × ${_num(l.qty)}';
    map.putIfAbsent(l.customerId, () => []).add(label);
  }

  (double?, double?, double?, String?) money(double? v, String? currency) {
    if (v == null) return (null, null, null, null);
    return switch (currency) {
      'USD' => (null, v, null, null),
      'SDG' || null => (v, null, null, null),
      _ => (null, null, v, currency),
    };
  }

  final customerRows = [
    for (final item in customers)
      () {
        final c = item.customer;
        final (sdg, usd, other, otherCur) = money(c.creditLimit, c.creditCurrency);
        return <Object?>[
          c.code,
          c.name,
          c.phone,
          c.company,
          c.city,
          name(c.categoryId),
          name(c.sourceId),
          c.dateAdded,
          c.accountManager,
          item.totalContacts,
          item.lastContact,
          item.nextFollowUp,
          c.notes,
          c.nameAlt,
          c.contactPerson,
          c.jobTitle,
          c.phone2,
          c.whatsapp,
          c.email,
          c.state,
          c.address,
          name(c.classId),
          name(c.typeId),
          name(c.statusId),
          splitIds(c.productIds).map(name).whereType<String>().join(', '),
          interestByCustomer[c.id]?.join(', '),
          ownsByCustomer[c.id]?.join(', '),
          c.commercialRegNo,
          c.taxNo,
          sdg,
          usd,
          other,
          otherCur,
          c.paymentTerms,
        ];
      }(),
  ];

  final followUpRows = [
    for (final item in interactions)
      if (o.inRange(item.interaction.occurredOn))
        () {
          final i = item.interaction;
          final overdue = i.nextFollowUp != null &&
              i.nextFollowUp!.isNotEmpty &&
              item.statusCode != 'CLOSED' &&
              i.nextFollowUp!.compareTo(data.today) < 0;
          return <Object?>[
            i.logNo,
            i.occurredOn,
            i.occurredTime,
            item.customerCode,
            item.customerName,
            item.customerPhone,
            ar ? item.typeAr : item.typeEn,
            i.subject,
            i.conversation,
            ar ? item.outcomeAr : item.outcomeEn,
            ar ? item.statusAr : item.statusEn,
            i.nextAction,
            i.nextFollowUp,
            i.handledBy,
            item.voiceNotes,
            overdue ? pick(_yes) : null,
          ];
        }(),
  ]..sort((a, b) {
      final d = (a[1] as String).compareTo(b[1] as String);
      return d != 0 ? d : (a[0] as int).compareTo(b[0] as int);
    });

  final reminderRows = [
    for (final item in data.reminders)
      if (o.inRange(item.reminder.dueDate) &&
          (item.reminder.customerId == null
              ? !o.hasCustomerFilter
              : ids.contains(item.reminder.customerId)))
        () {
          final r = item.reminder;
          final (sdg, usd, other, otherCur) = money(r.amount, r.currency);
          return <Object?>[
            r.seq,
            pick(_kindNames[r.kind] ?? (r.kind, r.kind)),
            item.customerCode,
            item.customerName,
            item.customerPhone,
            r.dueDate,
            r.dueTime,
            r.title,
            r.location,
            sdg,
            usd,
            other,
            otherCur,
            pick(_repeatNames[r.repeat] ?? (r.repeat, r.repeat)),
            pick(_reminderStatus[r.status] ?? (r.status, r.status)),
            r.notes,
          ];
        }(),
  ];

  final productRows = [
    for (final item in data.products)
      <Object?>[
        item.product.code,
        item.product.name,
        item.product.nameAlt,
        ar ? item.categoryAr : item.categoryEn,
        item.product.brand,
        item.product.model,
        item.product.priceSdg,
        item.product.priceUsd,
        item.product.stockQty,
        pick(item.product.active ? _yes : _no),
        item.interestedCount,
        item.ownedCount,
        item.product.notes,
      ],
  ];

  final linkRows = [
    for (final l in links)
      <Object?>[
        l.customerCode,
        l.customerName,
        l.productCode,
        l.productName,
        pick(l.relation == ProductRelation.owned ? _owns : _interest),
        l.qty,
        l.serialNo,
        l.purchaseDate,
        l.notes,
      ],
  ];

  final ledgerInScope = [
    for (final e in data.ledger)
      if (ids.contains(e.entry.customerId)) e,
  ];
  final ledgerRows = [
    for (final item in ledgerInScope)
      if (o.inRange(item.entry.entryDate))
        () {
          final e = item.entry;
          final debit = item.kind.debit;
          final (sdg, usd, other, otherCur) = money(e.amount, e.currency);
          return <Object?>[
            e.code,
            e.entryDate,
            item.customerCode,
            item.customerName,
            pick(_ledgerKindNames[e.kind] ?? (e.kind, e.kind)),
            e.reference,
            debit ? sdg : null,
            debit ? null : sdg,
            debit ? usd : null,
            debit ? null : usd,
            debit ? other : null,
            debit ? null : other,
            otherCur,
            debit ? (e.dueDate ?? e.entryDate) : null,
            ar ? item.methodAr : item.methodEn,
            e.chequeNo,
            e.chequeDueDate,
            e.notes,
          ];
        }(),
  ]..sort((a, b) {
      final d = (a[1] as String).compareTo(b[1] as String);
      return d != 0 ? d : (a[0] as String).compareTo(b[0] as String);
    });

  final ledgerByCustomer = <String, List<LedgerListItem>>{};
  for (final e in ledgerInScope) {
    ledgerByCustomer.putIfAbsent(e.entry.customerId, () => []).add(e);
  }
  final balanceRows = [
    for (final item in customers)
      if (ledgerByCustomer[item.customer.id] case final entries?)
        for (final b in computeBalances(
            entries.map((e) => lineOf(e.entry)),
            today: data.today))
          <Object?>[
            item.customer.code,
            item.customer.name,
            b.currency,
            b.balance,
            b.overdue,
            for (final bucket in AgingBucket.values) b.aging[bucket],
          ],
  ];

  final summaries = Summaries.build(
    interactions: interactions,
    customers: customers,
    options: o,
    today: data.today,
    weekStart: data.weekStart,
  );

  final typeOrder = _listNames.keys.toList();
  final sortedLookups = [...data.lookups]..sort((a, b) {
      final t = typeOrder.indexOf(a.type).compareTo(typeOrder.indexOf(b.type));
      return t != 0 ? t : a.sort.compareTo(b.sort);
    });
  final listRows = [
    for (final l in sortedLookups)
      if (l.deletedAt == null)
        <Object?>[
          pick(_listNames[l.type] ?? (l.type, l.type)),
          l.code,
          l.labelEn,
          l.labelAr,
          pick(l.active ? _yes : _no),
        ],
  ];

  final sheets = <((String, String), List<Col>, List<List<Object?>>)>[
    (WorkbookSheets.customers, customerCols, customerRows),
    (WorkbookSheets.followUps, followUpCols, followUpRows),
    (WorkbookSheets.reminders, reminderCols, reminderRows),
    (WorkbookSheets.products, productCols, productRows),
    (WorkbookSheets.customerProducts, customerProductCols, linkRows),
    (WorkbookSheets.ledger, ledgerCols, ledgerRows),
    (WorkbookSheets.balances, balanceCols, balanceRows),
    (WorkbookSheets.daily, dailyCols, summaries.dailyRows()),
    (WorkbookSheets.weekly, weeklyCols,
        summaries.weeklyRows(data.weekStart, data.weekLength)),
    (WorkbookSheets.monthly, monthlyCols, summaries.monthlyRows()),
    (WorkbookSheets.lists, listCols, listRows),
  ];

  final book = xl.Excel.createExcel();
  final first = pick(sheets.first.$1);
  book.rename(book.getDefaultSheet() ?? 'Sheet1', first);
  book.setDefaultSheet(first);
  final polish = <SheetPolish>[];
  for (final (names, cols, rows) in sheets) {
    polish.add(_writeSheet(book, pick(names), cols, rows, ar));
  }
  final raw = Uint8List.fromList(book.encode()!);
  return WorkbookResult(polishXlsx(raw, polish), {
    for (final (names, _, rows) in sheets) names.$1: rows.length,
  });
}

String _num(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// Builds the workbook in a background isolate. Top-level and not async on
/// purpose: a closure made inside an async widget method also captures the
/// widget state and its Future completer, which cannot be sent to another
/// isolate (the 0.7/0.8 "SendPort.send() restrictions" error on the phone).
Future<WorkbookResult> buildWorkbookInBackground(WorkbookData data) =>
    Isolate.run(() => buildWorkbook(data));
