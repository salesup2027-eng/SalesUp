import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/contact_actions.dart';

void main() {
  test('call link uses E.164 number', () {
    expect(callUri('+249912345678').toString(), 'tel:+249912345678');
    expect(callUri(null), isNull);
    expect(callUri(''), isNull);
  });

  test('WhatsApp link drops the plus sign', () {
    expect(whatsAppUri('+249912345678').toString(),
        'https://wa.me/249912345678');
    expect(whatsAppUri('+201001234567').toString(),
        'https://wa.me/201001234567');
    expect(whatsAppUri(null), isNull);
  });
}
