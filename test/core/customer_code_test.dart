import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/customer_code.dart';

void main() {
  test('formatCustomerCode pads to the digit count', () {
    expect(formatCustomerCode('C-', 1, 4), 'C-0001');
    expect(formatCustomerCode('C-', 123, 4), 'C-0123');
    expect(formatCustomerCode('G-', 7, 3), 'G-007');
    expect(formatCustomerCode('C-', 12345, 4), 'C-12345');
  });

  test('nextCustomerSequence uses the highest numeric suffix', () {
    expect(nextCustomerSequence([], 'C-'), 1);
    expect(nextCustomerSequence(['C-0001', 'C-0003', 'C-0002'], 'C-'), 4);
    expect(nextCustomerSequence(['C-0001', 'G-0009', 'C-ABC'], 'C-'), 2);
    expect(nextCustomerSequence(['G-0009'], 'G-'), 10);
  });

  test('CodeSettings.prefixFor', () {
    const off = CodeSettings(categoryPrefixes: {'GENSETS': 'G-'});
    expect(off.prefixFor('GENSETS'), 'C-');
    const on = CodeSettings(prefixByCategory: true, categoryPrefixes: {'GENSETS': 'G-'});
    expect(on.prefixFor('GENSETS'), 'G-');
    expect(on.prefixFor('SOLAR'), 'C-');
    expect(on.prefixFor(null), 'C-');
  });

  test('escapeLike', () {
    expect(escapeLike(r'50%_a\b'), r'50\%\_a\\b');
  });
}
