import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/contact_actions.dart';
import 'package:salesup/core/phone.dart';

void main() {
  test('call link uses the stored +249 number', () {
    expect(callUri('+249912345678').toString(), 'tel:+249912345678');
  });

  test('WhatsApp link uses digits only', () {
    expect(
      whatsAppUri('+249912345678').toString(),
      'https://wa.me/249912345678',
    );
    expect(
      whatsAppUri('+966501234567').toString(),
      'https://wa.me/966501234567',
    );
  });

  test('typed local number becomes a working link', () {
    final p = normalizePhone('0912 345 678').normalized;
    expect(callUri(p).toString(), 'tel:+249912345678');
    expect(whatsAppUri(p).toString(), 'https://wa.me/249912345678');
  });

  test('no phone gives no link', () {
    expect(callUri(null), isNull);
    expect(whatsAppUri(''), isNull);
  });
}
