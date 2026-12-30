part of 'sample_preservation.dart';

// Only the opt-in rebuilt draft path can regenerate package structure.
final _layoutSource = Expando<PmlSlide>();

void duplicateWithLayout(SlideEditorController c, int index) {
  final source = c.presentation.slides[index];
  final count = c.presentation.slides.length;
  c.duplicateSlide(index);
  if (c.presentation.slides.length > count) {
    _layoutSource[c.slide] = _layoutSource[source] ?? source;
  }
}

Future<Uint8List> rebuiltCopy(OfficeController editor) async {
  if (editor is! SlideEditorController) return _serialize(editor);
  final source = _sources[editor]!;
  final order = [
    for (final slide in editor.presentation.slides)
      source.slides.indexOf(_layoutSource[slide] ?? slide),
  ];
  final notes = [
    for (final slide in editor.presentation.slides)
      slide.notes.trim().isNotEmpty,
  ];
  final bytes = await editor.saveBytesAsync();
  return _repairDeckAsync(
    source.original,
    source.baseline,
    bytes,
    order,
    notes,
  );
}

Future<Uint8List> _repairDeckAsync(
  Uint8List original,
  Uint8List baseline,
  Uint8List bytes,
  List<int> order,
  List<bool> notes,
) => Isolate.run(() => _repairDeck(original, baseline, bytes, order, notes));

// The writer may resolve a new style by font/fill and ignore its number
// format. Snapshot the requested formats before serialization mutates them.
Future<Uint8List> _serialize(OfficeController editor) async {
  if (editor is! SheetEditorController) return editor.saveBytesAsync();
  final formats = editor.workbook.styles?.cellXfsNumFmt;
  if (formats == null) return editor.saveBytesAsync();
  final cells = <int, Map<String, int>>{};
  for (final (i, sheet) in editor.workbook.sheets.indexed) {
    for (final cell in sheet.allCells) {
      final id = formats.elementAtOrNull(cell.styleIndex);
      if (id != null && (id != 0 || cell.styleIndex != 0)) {
        (cells[i + 1] ??= {})[cell.ref.a1] = id;
      }
    }
  }
  final output = await editor.saveBytesAsync();
  return cells.isEmpty ? output : _repairCellsAsync(output, cells);
}

Future<Uint8List> _repairCellsAsync(
  Uint8List bytes,
  Map<int, Map<String, int>> formats,
) => Isolate.run(() => _repairCells(bytes, formats));

class _Package {
  _Package(Uint8List raw) : zip = ZipReader.fromBytes(raw);
  final ZipReader zip;
  final changes = <String, Uint8List>{};
  XmlDocument read(String name) =>
      XmlDocument.parse(utf8.decode(zip.read(name)));
  void write(String name, XmlDocument xml) {
    changes[name] = utf8.encode(xml.toXmlString());
  }

  Uint8List finish() {
    final writer = ZipWriter();
    for (final path in {...zip.fileNames, ...changes.keys}) {
      writer.addFile(path, changes[path] ?? zip.read(path));
    }
    return writer.close();
  }
}

Uint8List _repairCells(Uint8List bytes, Map<int, Map<String, int>> formats) {
  final book = _Package(bytes);
  const path = 'xl/styles.xml';
  final styles = book.read(path);
  final table = styles.root!.firstChild('cellXfs')!;
  final rows = table.childrenNamed('xf').toList();
  final cache = <(int, int), int>{};
  for (final entry in formats.entries) {
    final sheetPath = 'xl/worksheets/sheet${entry.key}.xml';
    final sheet = book.read(sheetPath);
    var dirty = false;
    for (final row
        in sheet.root!.firstChild('sheetData')!.childrenNamed('row')) {
      for (final cell in row.childrenNamed('c')) {
        final id = entry.value[cell.getAttribute('r')];
        if (id == null) continue;
        final index = int.parse(cell.getAttribute('s') ?? '0');
        final base = rows[index];
        if ((base.getAttribute('numFmtId') ?? '0') == '$id') continue;
        final target = cache.putIfAbsent((index, id), () {
          final copy = base.copy()
            ..setAttribute('numFmtId', '$id')
            ..setAttribute('applyNumberFormat', '1');
          final match = rows.indexWhere((xf) => _markup(xf) == _markup(copy));
          if (match >= 0) return match;
          table.addChild(copy);
          rows.add(copy);
          return rows.length - 1;
        });
        cell.setAttribute('s', '$target');
        dirty = true;
      }
    }
    if (dirty) book.write(sheetPath, sheet);
  }
  if (book.changes.isEmpty) return bytes;
  table.setAttribute('count', '${rows.length}');
  book.write(path, styles);
  return book.finish();
}

const _relationships =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

XmlDocument _links(_Package package, String path) => package.zip.contains(path)
    ? package.read(path)
    : XmlDocument.parse(
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"/>',
      );

XmlElement? _link(XmlDocument rels, String kind) => rels.root!.childElements
    .where((e) => e.getAttribute('Type') == '$_relationships/$kind')
    .firstOrNull;

void _setLink(XmlDocument rels, String kind, String target) {
  final existing = _link(rels, kind);
  if (existing != null) {
    existing.setAttribute('Target', target);
    return;
  }
  final ids = rels.root!.childElements.map((e) => e.getAttribute('Id')).toSet();
  var i = 1;
  while (ids.contains('rId$i')) {
    i++;
  }
  rels.root!.addChild(
    XmlElement(localName: 'Relationship')
      ..setAttribute('Id', 'rId$i')
      ..setAttribute('Type', '$_relationships/$kind')
      ..setAttribute('Target', target),
  );
}

Uint8List _repairDeck(
  Uint8List input,
  Uint8List baseline,
  Uint8List output,
  List<int> order,
  List<bool> notes,
) {
  final original = _Package(input);
  final before = ZipReader.fromBytes(baseline);
  final deck = _Package(output);
  const main = 'ppt/presentation.xml';
  final presentation = original.read(main);
  final root = presentation.root!;
  final old = root.firstChild('sldIdLst')!;
  final refs = original
      .read('ppt/_rels/presentation.xml.rels')
      .root!
      .childElements;
  final paths = [
    for (final slide in old.childrenNamed('sldId'))
      refs
          .firstWhere(
            (r) =>
                r.getAttribute('Id') ==
                slide.attributes
                    .firstWhere((a) => a.prefix == 'r' && a.localName == 'id')
                    .value,
          )
          .getAttribute('Target')!,
  ];
  // Retain masters, notes dimensions and default text styles. Only slide
  // order and relationship IDs come from the newly written presentation.
  final fresh = deck.read(main).root!.firstChild('sldIdLst')!;
  if (fresh.childrenNamed('sldId').length != order.length ||
      root.firstChild('sldMasterIdLst') == null) {
    _unsupported('missing presentation master or slide list');
  }
  root.children[root.children.indexOf(old)] = fresh.copy()..parent = root;
  deck.write(main, presentation);
  for (final (i, index) in order.indexed) {
    final n = i + 1;
    final source = paths[index < 0 ? 0 : index].split('/').last;
    final priorPath = 'ppt/slides/_rels/$source.rels';
    final originalLinks = _links(original, priorPath);
    final layout = _link(originalLinks, 'slideLayout')?.getAttribute('Target');
    if (layout == null) _unsupported('missing layout for slide $n');
    final path = 'ppt/slides/slide$n.xml';
    final relPath = 'ppt/slides/_rels/slide$n.xml.rels';
    final rels = _links(deck, relPath);
    _setLink(rels, 'slideLayout', layout);
    final basePath = 'ppt/slides/slide${index + 1}.xml';
    if (index >= 0 &&
        before.contains(basePath) &&
        listEquals(before.read(basePath), deck.zip.read(path)) &&
        originalLinks.root!.childElements.every(
          (r) => [
            'slideLayout',
            'notesSlide',
          ].contains(r.getAttribute('Type')?.split('/').last),
        )) {
      deck.changes[path] = original.zip.read('ppt/slides/$source');
    }
    if (notes[i]) {
      final note = 'notesSlide$n.xml';
      if (!deck.zip.contains('ppt/notesSlides/$note')) {
        _unsupported('missing notes for slide $n');
      }
      _setLink(rels, 'notesSlide', '../notesSlides/$note');
      final backPath = 'ppt/notesSlides/_rels/$note.rels';
      final back = _links(deck, backPath);
      _setLink(back, 'slide', '../slides/slide$n.xml');
      deck.write(backPath, back);
    } else {
      rels.root!.children.remove(_link(rels, 'notesSlide'));
    }
    deck.write(relPath, rels);
  }
  return deck.finish();
}
