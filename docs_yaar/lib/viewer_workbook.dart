part of 'sample_preservation.dart';

// The offline converter can drop adjacent inline strings. Normalize only the
// staged XLSX, leaving source bytes, identity and save revision untouched.
// A null result asks the caller to use Classic for unsupported layouts.
Future<Uint8List?> viewerWorkbook(Uint8List input) => Isolate.run(() {
  const strings = 'xl/sharedStrings.xml';
  const types = '[Content_Types].xml';
  const relPath = 'xl/_rels/workbook.xml.rels';
  const ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const limit = 4 * 1024 * 1024;
  try {
    final book = _Package(input);
    final existing = book.zip.contains(strings);
    XmlDocument? table;
    var index = 0;
    var moved = 0;
    for (final path in book.zip.fileNames) {
      if (!path.startsWith('xl/worksheets/') || !path.endsWith('.xml')) {
        continue;
      }
      final bytes = book.zip.read(path);
      final raw = utf8.decode(bytes);
      if (!raw.contains('inlineStr')) continue;
      if (bytes.length > limit) return null;
      final doc = XmlDocument.parse(raw);
      final rows = doc.root?.firstChild('sheetData')?.childrenNamed('row');
      if (rows == null || doc.root?.namespaceUri != ns) return null;
      var dirty = false;
      for (final row in rows) {
        for (final cell in row.childrenNamed('c')) {
          if (cell.getAttribute('t') != 'inlineStr') continue;
          final inline = cell.firstChild('is');
          if (inline == null) continue;
          if (cell.firstChild('f') != null ||
              cell.firstChild('v') != null ||
              inline.prefix.isNotEmpty ||
              ++moved > 50000) {
            return null;
          }
          if (table == null) {
            if (existing && book.zip.read(strings).length > limit) return null;
            table = existing
                ? book.read(strings)
                : XmlDocument.parse('<sst xmlns="$ns"/>');
            final root = table.root!;
            if (root.namespaceUri != ns ||
                root.prefix.isNotEmpty ||
                root.firstChild('extLst') != null) {
              return null;
            }
            index = root.childrenNamed('si').length;
            root.removeAttribute('count');
            root.removeAttribute('uniqueCount');
          }
          final item = inline.copy()..localName = 'si';
          table.root!.addChild(item);
          final value = XmlElement(localName: 'v', namespaceUri: ns)
            ..text = '${index++}';
          cell.children[cell.children.indexOf(inline)] = value;
          cell.setAttribute('t', 's');
          dirty = true;
        }
      }
      if (dirty) book.write(path, doc);
    }
    if (table == null) return input;
    final rels = _links(book, relPath);
    final link = _link(rels, 'sharedStrings');
    if (existing) {
      if (!const {
        'sharedStrings.xml',
        '/xl/sharedStrings.xml',
      }.contains(link?.getAttribute('Target'))) {
        return null;
      }
    } else {
      if (link != null) return null;
      _setLink(rels, 'sharedStrings', 'sharedStrings.xml');
      book.write(relPath, rels);
      final content = book.read(types);
      content.root!.addChild(
        XmlElement(localName: 'Override')
          ..setAttribute('PartName', '/$strings')
          ..setAttribute(
            'ContentType',
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml',
          ),
      );
      book.write(types, content);
    }
    book.write(strings, table);
    if (book.changes[strings]!.length > 12 * 1024 * 1024) return null;
    final output = book.finish();
    return output.length <= 24 * 1024 * 1024 ? output : null;
  } on Exception {
    return null;
  }
});
