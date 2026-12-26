import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:typed_data';

/// What to add to one sheet that the excel package cannot write itself:
/// right-to-left view, a frozen header row and an auto-filter.
class SheetPolish {
  const SheetPolish({
    required this.name,
    required this.columns,
    required this.rows,
    this.rtl = false,
    this.dropdowns = const {},
  });

  /// Sheet name as written in the workbook.
  final String name;

  /// Number of columns and rows (header included) for the filter range.
  final int columns;
  final int rows;
  final bool rtl;

  /// Drop-down lists: 1-based column → list range (`Lists!$A$2:$A$9`), for
  /// the rows under the header. Typing another value is still allowed.
  final Map<int, String> dropdowns;
}

/// One file inside a zip.
class ZipEntry {
  ZipEntry(this.name, this.data);
  final String name;
  Uint8List data;
}

/// `A`, `B` … `Z`, `AA` … for a 1-based column number.
String columnLetters(int n) {
  var s = '';
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

/// Adds frozen header, auto-filter and right-to-left view to the sheets of
/// an .xlsx made by the excel package. Unknown sheets are left as they are.
Uint8List polishXlsx(Uint8List xlsx, List<SheetPolish> sheets) {
  final entries = readZip(xlsx);
  final byName = {for (final e in entries) e.name: e};
  String text(String n) => utf8.decode(byName[n]!.data);
  void put(String n, String s) => byName[n]!.data = utf8.encode(s);

  final workbook = text('xl/workbook.xml');
  final rels = text('xl/_rels/workbook.xml.rels');
  final targets = <String, String>{};
  for (final m in RegExp(r'<Relationship [^>]*>').allMatches(rels)) {
    final tag = m.group(0)!;
    final id = RegExp(r'Id="([^"]+)"').firstMatch(tag)?.group(1);
    final target = RegExp(r'Target="([^"]+)"').firstMatch(tag)?.group(1);
    if (id != null && target != null) targets[id] = target;
  }

  final sheetTags = RegExp(r'<sheet [^>]*/>').allMatches(workbook).toList();
  final defined = StringBuffer();
  for (var index = 0; index < sheetTags.length; index++) {
    final tag = sheetTags[index].group(0)!;
    final name = _unescape(RegExp(r'name="([^"]*)"').firstMatch(tag)!.group(1)!);
    final rid = RegExp(r'r:id="([^"]+)"').firstMatch(tag)!.group(1)!;
    final polish = sheets.where((s) => s.name == name).firstOrNull;
    final target = targets[rid];
    if (polish == null || target == null) continue;
    final path = target.startsWith('/') ? target.substring(1) : 'xl/$target';
    if (!byName.containsKey(path)) continue;

    var xml = text(path);
    final pane = polish.rows > 1
        ? '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" '
            'state="frozen"/><selection pane="bottomLeft" activeCell="A2" '
            'sqref="A2"/>'
        : '';
    final view = '<sheetView${polish.rtl ? ' rightToLeft="1"' : ''} '
        'workbookViewId="0">$pane</sheetView>';
    xml = xml.replaceFirst(
        RegExp(r'<sheetView [^>]*/>|<sheetView [^>]*>.*?</sheetView>'), view);
    final lastCol = columnLetters(polish.columns);
    final ref = 'A1:$lastCol${polish.rows < 1 ? 1 : polish.rows}';
    if (polish.columns > 0 && !xml.contains('<autoFilter')) {
      xml = xml.replaceFirst('</sheetData>', '</sheetData><autoFilter ref="$ref"/>');
      defined.write('<definedName name="_xlnm._FilterDatabase" '
          'localSheetId="$index" hidden="1">'
          "'${_escape(name.replaceAll("'", "''"))}'!"
          '\$A\$1:\$$lastCol\$${polish.rows < 1 ? 1 : polish.rows}'
          '</definedName>');
    }
    if (polish.dropdowns.isNotEmpty) {
      final items = [
        for (final e in polish.dropdowns.entries)
          '<dataValidation type="list" allowBlank="1" showErrorMessage="0" '
              'sqref="${columnLetters(e.key)}2:${columnLetters(e.key)}2000">'
              '<formula1>${_escape(e.value)}</formula1></dataValidation>',
      ];
      final block = '<dataValidations count="${items.length}">'
          '${items.join()}</dataValidations>';
      // After autoFilter, before the page settings (order fixed by Excel).
      xml = xml.contains('<autoFilter')
          ? xml.replaceFirstMapped(
              RegExp('<autoFilter[^>]*/>'), (m) => '${m[0]}$block')
          : xml.replaceFirst('</sheetData>', '</sheetData>$block');
    }
    put(path, xml);
  }

  if (defined.isNotEmpty) {
    var wb = workbook;
    if (wb.contains('<definedNames/>')) {
      wb = wb.replaceFirst('<definedNames/>', '<definedNames>$defined</definedNames>');
    } else if (wb.contains('</definedNames>')) {
      wb = wb.replaceFirst('</definedNames>', '$defined</definedNames>');
    } else {
      wb = wb.replaceFirst('</sheets>', '</sheets><definedNames>$defined</definedNames>');
    }
    put('xl/workbook.xml', wb);
  }
  return writeZip(entries);
}

String _escape(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

// ---- Minimal zip reader / writer (stored + deflate) ----

final _raw = ZLibCodec(raw: true, level: 6);

/// Reads the files of a zip (stored or deflated entries); only the names
/// accepted by [where], if given.
List<ZipEntry> readZip(Uint8List bytes, {bool Function(String name)? where}) {
  final b = ByteData.sublistView(bytes);
  var eocd = bytes.length - 22;
  while (eocd >= 0 && b.getUint32(eocd, Endian.little) != 0x06054b50) {
    eocd--;
  }
  if (eocd < 0) throw const FormatException('Not a zip file');
  final count = b.getUint16(eocd + 10, Endian.little);
  var p = b.getUint32(eocd + 16, Endian.little);
  final out = <ZipEntry>[];
  for (var i = 0; i < count; i++) {
    if (b.getUint32(p, Endian.little) != 0x02014b50) {
      throw const FormatException('Bad zip directory');
    }
    final method = b.getUint16(p + 10, Endian.little);
    final compSize = b.getUint32(p + 20, Endian.little);
    final nameLen = b.getUint16(p + 28, Endian.little);
    final extraLen = b.getUint16(p + 30, Endian.little);
    final commentLen = b.getUint16(p + 32, Endian.little);
    final local = b.getUint32(p + 42, Endian.little);
    final name = utf8.decode(bytes.sublist(p + 46, p + 46 + nameLen),
        allowMalformed: true);
    if (where != null && !where(name)) {
      p += 46 + nameLen + extraLen + commentLen;
      continue;
    }
    final lNameLen = b.getUint16(local + 26, Endian.little);
    final lExtraLen = b.getUint16(local + 28, Endian.little);
    final start = local + 30 + lNameLen + lExtraLen;
    final comp = bytes.sublist(start, start + compSize);
    final data = switch (method) {
      0 => comp,
      8 => Uint8List.fromList(_raw.decode(comp)),
      _ => throw FormatException('Unsupported zip method $method'),
    };
    out.add(ZipEntry(name, data));
    p += 46 + nameLen + extraLen + commentLen;
  }
  return out;
}

/// Writes [entries] as a deflated zip.
Uint8List writeZip(List<ZipEntry> entries) {
  final body = BytesBuilder(copy: false);
  final dir = BytesBuilder(copy: false);
  var offset = 0;
  for (final e in entries) {
    final name = utf8.encode(e.name);
    final comp = Uint8List.fromList(_raw.encode(e.data));
    final crc = crc32(e.data);
    final local = ByteData(30)
      ..setUint32(0, 0x04034b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 0x0800, Endian.little) // UTF-8 names
      ..setUint16(8, 8, Endian.little)
      ..setUint16(10, 0, Endian.little)
      ..setUint16(12, 0x21, Endian.little) // 1980-01-01
      ..setUint32(14, crc, Endian.little)
      ..setUint32(18, comp.length, Endian.little)
      ..setUint32(22, e.data.length, Endian.little)
      ..setUint16(26, name.length, Endian.little)
      ..setUint16(28, 0, Endian.little);
    body
      ..add(local.buffer.asUint8List())
      ..add(name)
      ..add(comp);
    final central = ByteData(46)
      ..setUint32(0, 0x02014b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 20, Endian.little)
      ..setUint16(8, 0x0800, Endian.little)
      ..setUint16(10, 8, Endian.little)
      ..setUint16(12, 0, Endian.little)
      ..setUint16(14, 0x21, Endian.little)
      ..setUint32(16, crc, Endian.little)
      ..setUint32(20, comp.length, Endian.little)
      ..setUint32(24, e.data.length, Endian.little)
      ..setUint16(28, name.length, Endian.little)
      ..setUint32(42, offset, Endian.little);
    dir
      ..add(central.buffer.asUint8List())
      ..add(name);
    offset += 30 + name.length + comp.length;
  }
  final dirBytes = dir.toBytes();
  final end = ByteData(22)
    ..setUint32(0, 0x06054b50, Endian.little)
    ..setUint16(8, entries.length, Endian.little)
    ..setUint16(10, entries.length, Endian.little)
    ..setUint32(12, dirBytes.length, Endian.little)
    ..setUint32(16, offset, Endian.little);
  return (BytesBuilder(copy: false)
        ..add(body.toBytes())
        ..add(dirBytes)
        ..add(end.buffer.asUint8List()))
      .toBytes();
}

final List<int> _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int crc32(List<int> data) {
  var c = 0xFFFFFFFF;
  for (final x in data) {
    c = _crcTable[(c ^ x) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}
