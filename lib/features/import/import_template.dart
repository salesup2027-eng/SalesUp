import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;

import '../../data/daos/lookups_dao.dart';
import '../../data/db/database.dart';
import '../../core/reminders.dart' show currencies;
import '../export/xlsx_polish.dart';

/// Columns of the blank sheet (English, Arabic, list it picks from).
const List<(String, String, String?)> templateColumns = [
  ('Customer Name', 'اسم العميل', null),
  ('Phone', 'الهاتف', null),
  ('Phone 2', 'هاتف 2', null),
  ('WhatsApp', 'واتساب', null),
  ('Company', 'الشركة', null),
  ('Contact Person', 'الشخص المسؤول', null),
  ('City', 'المدينة', null),
  ('State', 'الولاية', null),
  ('Address', 'العنوان', null),
  ('Email', 'البريد الإلكتروني', null),
  ('Category', 'الفئة', LookupTypes.category),
  ('Source', 'المصدر', LookupTypes.source),
  ('Class', 'التصنيف', LookupTypes.customerClass),
  ('Customer Type', 'نوع العميل', LookupTypes.customerType),
  ('Status', 'الحالة', LookupTypes.customerStatus),
  ('Credit Limit', 'حد الائتمان', null),
  ('Currency', 'العملة', _currencyList),
  ('Notes', 'ملاحظات', null),
];

const _currencyList = 'currency';

String templateFileName(bool arabic) => arabic
    ? 'SalesUp_Customers_Template_AR.xlsx'
    : 'SalesUp_Customers_Template.xlsx';

/// A blank customers sheet with drop-down lists for the app's own choices.
Uint8List buildImportTemplate(List<Lookup> lookups, {required bool arabic}) {
  final customers = arabic ? 'العملاء' : 'Customers';
  final lists = arabic ? 'القوائم' : 'Lists';
  final book = xl.Excel.createExcel();
  book.rename(book.getDefaultSheet() ?? 'Sheet1', customers);
  book.setDefaultSheet(customers);
  final header = xl.CellStyle(
    bold: true,
    fontColorHex: xl.ExcelColor.white,
    backgroundColorHex: xl.ExcelColor.fromHexString('#0B6E4F'),
  );
  void put(String sheet, int col, int row, String text, {bool title = false}) =>
      book[sheet].updateCell(
        xl.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
        xl.TextCellValue(text),
        cellStyle: title ? header : null,
      );

  final dropdowns = <int, String>{};
  var listCol = 0;
  var longest = 1;
  for (var c = 0; c < templateColumns.length; c++) {
    final (en, ar, type) = templateColumns[c];
    put(customers, c, 0, arabic ? ar : en, title: true);
    book[customers].setColumnWidth(c, c == 0 ? 28 : 18);
    if (type == null) continue;
    final values = type == _currencyList
        ? currencies
        : [
            for (final l in lookups)
              if (l.type == type && l.active && l.deletedAt == null)
                arabic ? l.labelAr : l.labelEn,
          ];
    if (values.isEmpty) continue;
    put(lists, listCol, 0, arabic ? ar : en, title: true);
    book[lists].setColumnWidth(listCol, 22);
    for (var i = 0; i < values.length; i++) {
      put(lists, listCol, i + 1, values[i]);
    }
    if (values.length + 1 > longest) longest = values.length + 1;
    final letter = columnLetters(listCol + 1);
    dropdowns[c + 1] =
        "'$lists'!\$$letter\$2:\$$letter\$${values.length + 1}";
    listCol++;
  }
  return polishXlsx(Uint8List.fromList(book.encode()!), [
    SheetPolish(
      name: customers,
      columns: templateColumns.length,
      // Filter and drop-downs reach down to row 2000.
      rows: 2000,
      rtl: arabic,
      dropdowns: dropdowns,
    ),
    SheetPolish(name: lists, columns: listCol, rows: longest, rtl: arabic),
  ]);
}
