/// Customer code generation: prefix + zero-padded sequence (C-0001).

String formatCustomerCode(String prefix, int seq, int digits) =>
    '$prefix${seq.toString().padLeft(digits, '0')}';

/// Next sequence number for [prefix]: highest numeric suffix among
/// [existingCodes] that start with [prefix], plus one. Codes of soft-deleted
/// customers must be included so numbers are never reused.
int nextCustomerSequence(Iterable<String> existingCodes, String prefix) {
  var max = 0;
  for (final code in existingCodes) {
    if (!code.startsWith(prefix)) continue;
    final n = int.tryParse(code.substring(prefix.length));
    if (n != null && n > max) max = n;
  }
  return max + 1;
}

/// Customer-code settings (decision #9).
class CodeSettings {
  const CodeSettings({
    this.prefix = 'C-',
    this.digits = 4,
    this.prefixByCategory = false,
    this.categoryPrefixes = const {},
  });

  final String prefix;
  final int digits;
  final bool prefixByCategory;

  /// Category lookup code (e.g. `GENSETS`) → prefix (e.g. `G-`).
  final Map<String, String> categoryPrefixes;

  String prefixFor(String? categoryCode) {
    if (prefixByCategory && categoryCode != null) {
      final p = categoryPrefixes[categoryCode];
      if (p != null && p.trim().isNotEmpty) return p.trim();
    }
    return prefix;
  }
}

/// Escapes `%`, `_` and `\` for `LIKE ? ESCAPE '\'`.
String escapeLike(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('%', r'\%')
    .replaceAll('_', r'\_');
