import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/data/daos/products_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/features/export/excel_export.dart';
import 'package:salesup/features/export/xlsx_polish.dart';

void main() {
  const product = Product(
    id: 'p1',
    createdAt: '',
    updatedAt: '',
    deviceId: 'd',
    code: 'P-0001',
    name: 'Diesel genset 100 kVA',
    brand: 'Perkins',
    priceSdg: 45000000,
    priceUsd: 18000.5,
    active: true,
  );
  final items = [
    const ProductListItem(
      product: product,
      categoryEn: 'Gensets',
      categoryAr: 'مولدات',
      interestedCount: 3,
      ownedCount: 2,
    ),
  ];

  test('products: English headers and values', () {
    final book = Excel.decodeBytes(buildProductsXlsx(items, arabic: false));
    final sheet = book['Products'];
    final header = sheet.row(0).map((c) => c?.value.toString()).toList();
    expect(header.take(4),
        ['Product Code', 'Product Name', 'Name (other language)', 'Category']);
    final row = sheet.row(1).map((c) => c?.value.toString()).toList();
    expect(row[0], 'P-0001');
    expect(row[3], 'Gensets');
    expect(row[4], 'Perkins');
    expect(row[6], '45000000');
    expect(row[7], '18000.5');
    expect(row[9], 'Yes');
    expect(row[10], '3');
  });

  test('products: Arabic headers and values', () {
    final book = Excel.decodeBytes(buildProductsXlsx(items, arabic: true));
    final sheet = book['المنتجات'];
    expect(sheet.row(0).first?.value.toString(), 'رمز المنتج');
    final xml = String.fromCharCodes(readZip(buildProductsXlsx(items, arabic: true))
        .firstWhere((e) => e.name.startsWith('xl/worksheets/sheet'))
        .data);
    expect(xml, contains('rightToLeft="1"'));
    expect(sheet.row(1)[3]?.value.toString(), 'مولدات');
    expect(sheet.row(1)[9]?.value.toString(), 'نعم');
  });
}
