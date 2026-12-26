import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import '../../core/clock.dart';
import '../export/xlsx_polish.dart';

/// Reads the cell values of an .xlsx or .csv file as plain text.
///
/// The excel package is not used here: it returns formulas instead of their
/// results and fails on some files made by other apps. Only the values are
/// needed, so the sheet XML is read directly.
class RawSheet {
  const RawSheet(this.name, this.rows);
  final String name;

  /// Row 0 is row 1 of the sheet. Empty rows are kept (as empty lists) so
  /// row numbers match what the user sees in Excel.
  final List<List<String>> rows;
}

enum SheetReadProblem {
  /// Old .xls, or an .xlsx protected with a password.
  oldOrProtected,
  notSpreadsheet,
  tooLarge,

  /// A .csv that is not UTF-8.
  csvEncoding,
  empty,
}

class SheetReadException implements Exception {
  const SheetReadException(this.problem);
  final SheetReadProblem problem;
  @override
  String toString() => 'SheetReadException(${problem.name})';
}

const maxImportFileBytes = 20 * 1024 * 1024;
const maxImportRows = 20000;
const _maxColumns = 200;

/// Runs [readSheets] in the background. Kept as a top-level function that is
/// not async: the isolate must receive the bytes only, never a screen.
Future<List<RawSheet>> readSheetsInBackground(Uint8List bytes) =>
    Isolate.run(() => readSheets(bytes));

List<RawSheet> readSheets(Uint8List bytes) {
  if (bytes.isEmpty) throw const SheetReadException(SheetReadProblem.empty);
  if (bytes.length > maxImportFileBytes) {
    throw const SheetReadException(SheetReadProblem.tooLarge);
  }
  final List<RawSheet> sheets;
  if (_startsWith(bytes, const [0x50, 0x4B])) {
    try {
      sheets = _readXlsx(bytes);
    } on SheetReadException {
      rethrow;
    } catch (_) {
      throw const SheetReadException(SheetReadProblem.notSpreadsheet);
    }
  } else if (_startsWith(bytes, const [0xD0, 0xCF, 0x11, 0xE0])) {
    throw const SheetReadException(SheetReadProblem.oldOrProtected);
  } else {
    sheets = [RawSheet('CSV', parseCsv(_decodeText(bytes)))];
  }
  final used = [
    for (final s in sheets)
      if (s.rows.any((r) => r.any((c) => c.isNotEmpty))) s,
  ];
  if (used.isEmpty) throw const SheetReadException(SheetReadProblem.empty);
  return used;
}

bool _startsWith(Uint8List b, List<int> magic) {
  if (b.length < magic.length) return false;
  for (var i = 0; i < magic.length; i++) {
    if (b[i] != magic[i]) return false;
  }
  return true;
}

final _invisible =
    RegExp('[\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]');

/// Trims [s] and removes invisible direction marks.
String cleanCell(String s) => s
    .replaceAll(_invisible, '')
    .replaceAll('\u00A0', ' ')
    .replaceAll('\r\n', '\n')
    .trim();

// ---- CSV ----

String _decodeText(Uint8List bytes) {
  if (_startsWith(bytes, const [0xFF, 0xFE]) ||
      _startsWith(bytes, const [0xFE, 0xFF])) {
    final little = bytes[0] == 0xFF;
    final data = ByteData.sublistView(bytes);
    return String.fromCharCodes([
      for (var i = 2; i + 1 < bytes.length; i += 2)
        data.getUint16(i, little ? Endian.little : Endian.big),
    ]);
  }
  if (bytes.contains(0)) {
    throw const SheetReadException(SheetReadProblem.notSpreadsheet);
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    throw const SheetReadException(SheetReadProblem.csvEncoding);
  }
}

/// CSV with `,`, `;` or tab between values (whichever the first line uses
/// most) and `"` quotes.
List<List<String>> parseCsv(String text) {
  final src = text.startsWith('\uFEFF') ? text.substring(1) : text;
  final firstLine = src.split('\n').first.replaceAll(RegExp('"[^"]*"'), '');
  var delimiter = ',';
  for (final d in const [';', '\t']) {
    if (d.allMatches(firstLine).length >
        delimiter.allMatches(firstLine).length) {
      delimiter = d;
    }
  }
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  void endCell() {
    if (row.length < _maxColumns) row.add(cleanCell(cell.toString()));
    cell.clear();
  }

  void endRow() {
    endCell();
    rows.add(row.every((c) => c.isEmpty) ? const [] : row);
    if (rows.length > maxImportRows) {
      throw const SheetReadException(SheetReadProblem.tooLarge);
    }
    row = <String>[];
  }

  for (var i = 0; i < src.length; i++) {
    final ch = src[i];
    if (quoted) {
      if (ch != '"') {
        cell.write(ch);
      } else if (i + 1 < src.length && src[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (ch == '"' && cell.toString().trim().isEmpty) {
      cell.clear();
      quoted = true;
    } else if (ch == delimiter) {
      endCell();
    } else if (ch == '\n') {
      endRow();
    } else {
      cell.write(ch);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

// ---- XLSX ----

final _sheetTag = RegExp(r'<sheet\b[^>]*>');
final _rowTag = RegExp(r'<row\b([^>]*?)(?:/>|>(.*?)</row>)', dotAll: true);
final _cellTag = RegExp(r'<c\b([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true);
final _valueTag = RegExp(r'<v\b[^>]*>(.*?)</v>', dotAll: true);
final _textTag = RegExp(r'<t\b[^>]*?(?:/>|>(.*?)</t>)', dotAll: true);
final _phonetic = RegExp(r'<rPh\b.*?</rPh>', dotAll: true);
final _refLetters = RegExp(r'^[A-Z]+');

String? _attr(String tag, String name) =>
    RegExp('(?:^|\\s)$name="([^"]*)"').firstMatch(tag)?.group(1);

List<RawSheet> _readXlsx(Uint8List bytes) {
  final files = {
    for (final e in readZip(bytes,
        where: (n) => n.endsWith('.xml') || n.endsWith('.rels')))
      e.name: e.data,
  };
  // Some writers prefix every tag (<x:row>); drop the prefix.
  String? xml(String name) {
    final data = files[name];
    if (data == null) return null;
    final s = utf8.decode(data, allowMalformed: true);
    return s.replaceAllMapped(
        RegExp(r'<(/?)[A-Za-z][\w.-]*:'), (m) => '<${m[1]}');
  }

  final workbook = xml('xl/workbook.xml');
  if (workbook == null) {
    throw const SheetReadException(SheetReadProblem.notSpreadsheet);
  }
  final targets = <String, String>{};
  for (final m in RegExp(r'<Relationship\b[^>]*>')
      .allMatches(xml('xl/_rels/workbook.xml.rels') ?? '')) {
    final id = _attr(m[0]!, 'Id');
    final target = _attr(m[0]!, 'Target');
    if (id != null && target != null) targets[id] = target;
  }
  final date1904 =
      RegExp(r'date1904="(?:1|true)"').hasMatch(workbook);
  final strings = [
    for (final m in RegExp(r'<si\b[^>]*?(?:/>|>(.*?)</si>)', dotAll: true)
        .allMatches(xml('xl/sharedStrings.xml') ?? ''))
      _joinText(m[1] ?? ''),
  ];
  final dateStyles = _dateStyles(xml('xl/styles.xml') ?? '');

  final out = <RawSheet>[];
  for (final m in _sheetTag.allMatches(workbook)) {
    final tag = m[0]!;
    // Hidden sheets (e.g. Lists) are not data.
    if ((_attr(tag, 'state') ?? 'visible') != 'visible') continue;
    final target = targets[
        RegExp(r'\s\w+:id="([^"]*)"').firstMatch(tag)?.group(1) ?? ''];
    if (target == null) continue;
    final path = target.startsWith('/') ? target.substring(1) : 'xl/$target';
    final sheetXml = xml(path);
    if (sheetXml == null) continue;
    out.add(RawSheet(
      _unescape(_attr(tag, 'name') ?? ''),
      _readRows(sheetXml, strings, dateStyles, date1904),
    ));
  }
  return out;
}

List<List<String>> _readRows(String xml, List<String> strings,
    Set<int> dateStyles, bool date1904) {
  final rows = <List<String>>[];
  var next = 0;
  for (final m in _rowTag.allMatches(xml)) {
    final index = (int.tryParse(_attr(m[1]!, 'r') ?? '') ?? next + 1) - 1;
    next = index + 1;
    final cells = <String>[];
    var col = 0;
    for (final c in _cellTag.allMatches(m[2] ?? '')) {
      final attrs = c[1]!;
      final letters = _refLetters.stringMatch(_attr(attrs, 'r') ?? '');
      if (letters != null) col = _columnIndex(letters);
      if (col >= _maxColumns) break;
      final value = _cellValue(attrs, c[2] ?? '', strings, dateStyles, date1904);
      if (value.isNotEmpty) {
        while (cells.length < col) {
          cells.add('');
        }
        cells.add(value);
      }
      col++;
    }
    if (cells.isEmpty) continue;
    if (index >= maxImportRows) {
      throw const SheetReadException(SheetReadProblem.tooLarge);
    }
    while (rows.length < index) {
      rows.add(const []);
    }
    rows.add(cells);
  }
  return rows;
}

int _columnIndex(String letters) {
  var n = 0;
  for (final u in letters.codeUnits) {
    n = n * 26 + (u - 64);
  }
  return n - 1;
}

String _cellValue(String attrs, String body, List<String> strings,
    Set<int> dateStyles, bool date1904) {
  final type = _attr(attrs, 't') ?? 'n';
  if (type == 'inlineStr') return cleanCell(_joinText(body));
  final raw = _valueTag.firstMatch(body)?.group(1);
  if (raw == null) return '';
  switch (type) {
    case 's':
      final i = int.tryParse(raw.trim());
      return i == null || i < 0 || i >= strings.length
          ? ''
          : cleanCell(strings[i]);
    case 'str':
      return cleanCell(_unescape(raw));
    case 'b':
      return raw.trim() == '1' ? 'TRUE' : 'FALSE';
    case 'e':
      return '';
    case 'd':
      return raw.trim();
    default:
      final n = double.tryParse(raw.trim());
      if (n == null) return cleanCell(_unescape(raw));
      final style = int.tryParse(_attr(attrs, 's') ?? '');
      if (style != null && dateStyles.contains(style)) {
        final iso = excelSerialToIso(n, date1904: date1904);
        if (iso != null) return iso;
      }
      return plainNumber(n);
  }
}

/// `9.12345678E8` → `912345678`, `2.50` → `2.5`.
String plainNumber(double n) =>
    n == n.roundToDouble() && n.abs() < 1e15 ? '${n.toInt()}' : '$n';

/// Excel day number → `YYYY-MM-DD`, or null outside 1950–2100 (so a phone
/// number or an amount is never read as a date).
String? excelSerialToIso(double serial, {bool date1904 = false}) {
  final days = serial.floor() + (date1904 ? 1462 : 0);
  if (days < 18264 || days > 73415) return null;
  return isoDate(DateTime.utc(1899, 12, 30).add(Duration(days: days)));
}

/// Cell style numbers whose number format is a date.
Set<int> _dateStyles(String styles) {
  final custom = <int>{};
  for (final m in RegExp(r'<numFmt\b[^>]*>').allMatches(styles)) {
    final id = int.tryParse(_attr(m[0]!, 'numFmtId') ?? '');
    final code = _unescape(_attr(m[0]!, 'formatCode') ?? '')
        .replaceAll(RegExp(r'"[^"]*"|\\.|\[[^\]]*\]'), '')
        .toLowerCase();
    if (id != null && (code.contains('y') || code.contains('d'))) {
      custom.add(id);
    }
  }
  final xfs = RegExp(r'<cellXfs\b.*?</cellXfs>', dotAll: true)
      .stringMatch(styles);
  if (xfs == null) return const {};
  final out = <int>{};
  var i = 0;
  for (final m in RegExp(r'<xf\b[^>]*>').allMatches(xfs)) {
    final id = int.tryParse(_attr(m[0]!, 'numFmtId') ?? '') ?? 0;
    if ((id >= 14 && id <= 17) ||
        id == 22 ||
        (id >= 27 && id <= 31) ||
        id == 36 ||
        (id >= 50 && id <= 58) ||
        custom.contains(id)) {
      out.add(i);
    }
    i++;
  }
  return out;
}

String _joinText(String xml) => [
      for (final m in _textTag.allMatches(xml.replaceAll(_phonetic, '')))
        _unescape(m[1] ?? ''),
    ].join();

final _entity = RegExp(r'&(#x[0-9A-Fa-f]+|#[0-9]+|lt|gt|quot|apos|amp);');

String _unescape(String s) => s
    .replaceAllMapped(_entity, (m) {
      final e = m[1]!;
      switch (e) {
        case 'lt':
          return '<';
        case 'gt':
          return '>';
        case 'quot':
          return '"';
        case 'apos':
          return "'";
        case 'amp':
          return '&';
      }
      final code = e.startsWith('#x')
          ? int.tryParse(e.substring(2), radix: 16)
          : int.tryParse(e.substring(1));
      return code == null || code > 0x10FFFF ? '' : String.fromCharCode(code);
    })
    .replaceAll('_x000D_', '');
