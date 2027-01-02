import 'dart:convert';
import 'dart:typed_data';

const openDocumentFormats = {'odt', 'ods', 'odp'};
const textPreviewFormats = {'rtf', ...openDocumentFormats};
const textFormats = {'csv', 'tsv', 'txt', ...textPreviewFormats};
bool isPlainPreview(String type) => const {'txt', 'rtf', 'odt', 'odp'}.contains(type);

String _decode(Uint8List bytes) {
  // UTF-32 LE shares the first two bytes of the UTF-16 LE marker.
  if (bytes.length >= 4) {
    final data = ByteData.sublistView(bytes);
    final bom = data.getUint32(0);
    if (bom == 0xfffe0000 || bom == 0x0000feff) {
      if (bytes.length % 4 != 0) throw const FormatException('Invalid UTF-32');
      final order = bom == 0xfffe0000 ? Endian.little : Endian.big;
      final text = StringBuffer();
      for (var i = 4; i < bytes.length; i += 4) {
        final scalar = data.getUint32(i, order);
        if (scalar > 0x10ffff || (scalar >= 0xd800 && scalar <= 0xdfff)) {
          throw const FormatException('Invalid UTF-32');
        }
        text.writeCharCode(scalar);
      }
      return text.toString();
    }
  }
  if (bytes.length >= 2 &&
      (bytes[0] == 255 && bytes[1] == 254 ||
          bytes[0] == 254 && bytes[1] == 255)) {
    if (bytes.length.isOdd) throw const FormatException('Invalid UTF-16');
    final data = ByteData.sublistView(bytes);
    final order = bytes.first == 255 ? Endian.little : Endian.big;
    final units = Uint16List(bytes.length ~/ 2 - 1);
    for (var i = 0; i < units.length; i++) {
      units[i] = data.getUint16(2 * i + 2, order);
    }
    return String.fromCharCodes(units);
  }
  return utf8.decode(bytes);
}

// Count separators outside quoted fields on the first non-empty record.
String _delimiter(String source) {
  final counts = {',': 0, ';': 0, '\t': 0};
  var quoted = false;
  for (var i = 0; i < source.length; i++) {
    final ch = source[i];
    if (ch == '"') quoted = !quoted;
    if (quoted) continue;
    if (ch == '\r' || ch == '\n') {
      if (i == 0 || source[i - 1] == '\r' || source[i - 1] == '\n') continue;
      break;
    }
    if (counts.containsKey(ch)) counts[ch] = counts[ch]! + 1;
  }
  return counts.keys.reduce((a, b) => counts[a]! >= counts[b]! ? a : b);
}

class TextTable {
  const TextTable(this.rows, this.columns);
  final List<List<String>> rows;
  final int columns;
}

// Text only. Never pass imported values to the formula evaluator.
TextTable parseText(Uint8List bytes, String type, {String? delimiter}) {
  var source = _decode(bytes);
  if (source.isEmpty || source.contains(RegExp(r'[\x00-\x08\x0B\x0E-\x1F]'))) {
    throw const FormatException('Invalid text');
  }
  final rows = <List<String>>[];
  var columns = 1;
  var fields = 0;
  void add(List<String> row) {
    if (rows.length >= 100000) throw const FormatException('Preview limit');
    if (row.length > columns) columns = row.length;
    rows.add(row);
  }

  if (isPlainPreview(type)) {
    for (final line in LineSplitter.split(source)) {
      if (line.length > 65536) throw const FormatException('Preview limit');
      add([line]);
    }
    return TextTable(rows, 1);
  }
  var separator =
      delimiter ?? (type == 'tsv' || type == 'ods' ? '\t' : _delimiter(source));
  final directive = RegExp(
    r'^sep=([,;\t])(?:\r\n|\r|\n)',
    caseSensitive: false,
  ).firstMatch(source);
  if (type == 'csv' && directive != null) {
    separator = delimiter ?? directive[1]!;
    source = source.substring(directive.end);
  }
  var row = <String>[];
  var start = 0;
  var quoted = false;
  var closed = false;
  for (var i = 0; i <= source.length; i++) {
    if (i - start > 65536) throw const FormatException('Preview limit');
    final end = i == source.length;
    final ch = end ? '' : source[i];
    if (quoted) {
      if (end) throw const FormatException('Unclosed quote');
      if (ch == '"') {
        if (i + 1 < source.length && source[i + 1] == '"') {
          i++;
        } else {
          quoted = false;
          closed = true;
        }
      }
      continue;
    }
    if (ch == '"' && i == start) {
      quoted = true;
      continue;
    }
    if (!end && ch != separator && ch != '\r' && ch != '\n') {
      if (closed) throw const FormatException('Unexpected text after quote');
      continue;
    }
    if (end && start == i && row.isEmpty) break;
    if (++fields > 250000 || row.length >= 256) {
      throw const FormatException('Preview limit');
    }
    row.add(
      closed
          ? source.substring(start + 1, i - 1).replaceAll('""', '"')
          : source.substring(start, i),
    );
    closed = false;
    if (ch != separator) {
      add(row);
      row = <String>[];
      if (ch == '\r' && i + 1 < source.length && source[i + 1] == '\n') i++;
    }
    start = i + 1;
  }
  if (rows.isEmpty) throw const FormatException('Empty table');
  return TextTable(rows, columns);
}
