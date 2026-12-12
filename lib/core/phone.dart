/// Phone normalisation for Sudan (+249).
///
/// Accepted inputs (spaces, dashes, brackets ignored; Arabic-Indic digits ok):
///   0912345678, 912345678, 249912345678, +249 912 345 678, 00249912345678
///   → +249912345678
/// Sudanese numbers have 9 national digits starting with 1 or 9.
/// Other international numbers (+20…, +966…) are kept in E.164 form.
class PhoneResult {
  const PhoneResult._(this.normalized, this.valid, this.isSudan);

  /// E.164 form (`+249912345678`), or null when the input is blank/invalid.
  final String? normalized;

  /// True for blank input (phone is optional) and for valid numbers.
  final bool valid;
  final bool isSudan;

  bool get isEmpty => valid && normalized == null;

  static const empty = PhoneResult._(null, true, false);
  static const invalid = PhoneResult._(null, false, false);
}

const sudanCountryCode = '249';

String _asciiDigits(String input) {
  final b = StringBuffer();
  for (final r in input.runes) {
    if (r >= 0x0660 && r <= 0x0669) {
      b.writeCharCode(0x30 + r - 0x0660); // Arabic-Indic ٠-٩
    } else if (r >= 0x06F0 && r <= 0x06F9) {
      b.writeCharCode(0x30 + r - 0x06F0); // Eastern Arabic ۰-۹
    } else {
      b.writeCharCode(r);
    }
  }
  return b.toString();
}

String digitsOnly(String input) =>
    _asciiDigits(input).replaceAll(RegExp(r'[^0-9]'), '');

PhoneResult _sudan(String national) {
  var n = national;
  if (n.startsWith('0')) n = n.substring(1);
  if (n.length == 9 && (n.startsWith('9') || n.startsWith('1'))) {
    return PhoneResult._('+$sudanCountryCode$n', true, true);
  }
  return PhoneResult.invalid;
}

PhoneResult normalizePhone(String? input) {
  if (input == null) return PhoneResult.empty;
  final trimmed = _asciiDigits(input).trim();
  if (trimmed.isEmpty) return PhoneResult.empty;

  var digits = digitsOnly(trimmed);
  if (digits.isEmpty) return PhoneResult.invalid;

  var international = trimmed.startsWith('+');
  if (!international && digits.startsWith('00')) {
    digits = digits.substring(2);
    international = true;
  }

  if (international) {
    if (digits.startsWith(sudanCountryCode)) {
      return _sudan(digits.substring(sudanCountryCode.length));
    }
    if (digits.length >= 8 && digits.length <= 15 && !digits.startsWith('0')) {
      return PhoneResult._('+$digits', true, false);
    }
    return PhoneResult.invalid;
  }

  if (digits.startsWith(sudanCountryCode) && digits.length == 12) {
    return _sudan(digits.substring(3));
  }
  if (digits.length == 10 && digits.startsWith('0')) return _sudan(digits);
  if (digits.length == 9) return _sudan(digits);
  return PhoneResult.invalid;
}

/// `+249912345678` → `+249 912 345 678` (other numbers returned unchanged).
String formatPhoneDisplay(String? e164) {
  if (e164 == null || e164.isEmpty) return '';
  if (e164.startsWith('+249') && e164.length == 13) {
    final n = e164.substring(4);
    return '+249 ${n.substring(0, 3)} ${n.substring(3, 6)} ${n.substring(6)}';
  }
  return e164;
}

/// Digits to match against stored phones when searching: drops the 00 /
/// 249 / leading-zero prefixes so "0912 3" finds "+2499123…".
String phoneSearchDigits(String term) {
  var d = digitsOnly(term);
  if (d.startsWith('00')) d = d.substring(2);
  if (d.startsWith(sudanCountryCode) && d.length > 3) d = d.substring(3);
  while (d.startsWith('0')) {
    d = d.substring(1);
  }
  return d;
}
