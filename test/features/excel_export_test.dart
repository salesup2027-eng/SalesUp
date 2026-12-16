import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/data/daos/customers_dao.dart';
import 'package:salesup/data/daos/reminders_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/features/export/excel_export.dart';

Customer _customer() => const Customer(
      id: 'c1',
      createdAt: '2026-12-01T00:00:00Z',
      updatedAt: '2026-12-01T00:00:00Z',
      deviceId: 'd',
      code: 'C-0007',
      name: 'Red Sea Trading',
      phone: '+249912000001',
      categoryId: 'g',
      classId: 'a',
      productIds: 'g,s',
      dateAdded: '2026-12-01',
      creditLimit: 2500000,
      creditCurrency: 'SDG',
    );

Lookup _lookup(String id, String en, String ar) => Lookup(
      id: id,
      createdAt: '',
      updatedAt: '',
      deviceId: 'd',
      type: 't',
      code: id,
      labelEn: en,
      labelAr: ar,
      sort: 1,
      active: true,
      isSystem: false,
    );

void main() {
  final lookups = {
    'g': _lookup('g', 'Gensets', 'مولدات'),
    's': _lookup('s', 'Solar', 'طاقة شمسية'),
    'a': _lookup('a', 'Class A', 'فئة A'),
  };
  final items = [
    CustomerListItem(
      customer: _customer(),
      totalContacts: 4,
      lastContact: '2026-12-10',
      nextFollowUp: '2026-12-20',
    ),
  ];

  test('customers: workbook columns first, English headers', () {
    final bytes = buildCustomersXlsx(items, lookups: lookups, arabic: false);
    final book = Excel.decodeBytes(bytes);
    final sheet = book['Customers'];
    final header = sheet.row(0).map((c) => c?.value.toString()).toList();
    expect(header.take(13), [
      'Customer ID', 'Customer Name', 'Phone', 'Company', 'City', 'Category',
      'Source', 'Date Added', 'Account Manager', 'Total Contacts',
      'Last Contact', 'Next Follow-up', 'Notes',
    ]);
    expect(header, hasLength(customerHeaders.length));
    final row = sheet.row(1);
    expect(row[0]!.value.toString(), 'C-0007');
    expect(row[5]!.value.toString(), 'Gensets');
    expect(row[9]!.value.toString(), '4');
    expect(row[header.indexOf('Class')]!.value.toString(), 'Class A');
    expect(row[header.indexOf('Product Interest')]!.value.toString(),
        'Gensets, Solar');
    expect(row[header.indexOf('Credit Limit')]!.value.toString(), '2500000');
    expect(sheet.maxRows, 2);
  });

  test('customers: Arabic headers and names, right-to-left sheet', () {
    final bytes = buildCustomersXlsx(items, lookups: lookups, arabic: true);
    final book = Excel.decodeBytes(bytes);
    final sheet = book['العملاء'];
    expect(sheet.row(0).first!.value.toString(), 'رقم العميل');
    expect(sheet.row(1)[5]!.value.toString(), 'مولدات');
  });

  test('reminders sheet', () {
    const r = Reminder(
      id: 'r1',
      createdAt: '',
      updatedAt: '',
      deviceId: 'd',
      seq: 3,
      kind: 'PAYMENT',
      dueDate: '2026-12-20',
      dueTime: '09:00',
      amount: 150000,
      currency: 'SDG',
      repeat: 'monthly',
      alerts: '1440',
      status: 'open',
    );
    final bytes = buildRemindersXlsx(
      [const ReminderListItem(reminder: r, customerName: 'Red Sea', customerCode: 'C-0007')],
      arabic: false,
    );
    final sheet = Excel.decodeBytes(bytes)['Reminders'];
    final row = sheet.row(1).map((c) => c?.value.toString()).toList();
    expect(row[0], '3');
    expect(row[1], 'Payment due');
    expect(row[3], 'Red Sea');
    expect(row[9], '150000');
    expect(row[11], 'Monthly');
    expect(exportFileName('Reminders', '2026-12-15'),
        'SalesUp_Reminders_2026-12-15.xlsx');
  });
}
