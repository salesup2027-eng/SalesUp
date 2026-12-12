import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/phone.dart';

void main() {
  group('normalizePhone (Sudan)', () {
    const expected = '+249912345678';
    for (final input in [
      '0912345678',
      '0912 345 678',
      '091-234-5678',
      '912345678',
      '249912345678',
      '+249912345678',
      '+249 912 345 678',
      '00249912345678',
      '+249 0912345678',
      '٠٩١٢٣٤٥٦٧٨',
    ]) {
      test('"$input" → $expected', () {
        final r = normalizePhone(input);
        expect(r.valid, isTrue);
        expect(r.isSudan, isTrue);
        expect(r.normalized, expected);
      });
    }

    test('01xxxxxxxx numbers become +2491…', () {
      expect(normalizePhone('0123456789').normalized, '+249123456789');
    });

    test('Excel sample format', () {
      expect(normalizePhone('+249 912 000 001').normalized, '+249912000001');
    });

    test('blank is valid and empty', () {
      expect(normalizePhone('').isEmpty, isTrue);
      expect(normalizePhone('   ').isEmpty, isTrue);
      expect(normalizePhone(null).isEmpty, isTrue);
    });

    test('invalid numbers', () {
      for (final bad in ['12345', '0812345678', '09123', 'abc', '+249 812 345 678', '091234567890']) {
        expect(normalizePhone(bad).valid, isFalse, reason: bad);
      }
    });

    test('other countries kept in E.164', () {
      final r = normalizePhone('+20 100 123 4567');
      expect(r.valid, isTrue);
      expect(r.isSudan, isFalse);
      expect(r.normalized, '+201001234567');
    });
  });

  test('formatPhoneDisplay', () {
    expect(formatPhoneDisplay('+249912000001'), '+249 912 000 001');
    expect(formatPhoneDisplay('+201001234567'), '+201001234567');
    expect(formatPhoneDisplay(null), '');
  });

  test('phoneSearchDigits drops prefixes', () {
    expect(phoneSearchDigits('0912'), '912');
    expect(phoneSearchDigits('+249 912'), '912');
    expect(phoneSearchDigits('00249912'), '912');
    expect(phoneSearchDigits('345 678'), '345678');
  });
}
