import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter/painting.dart' show Color, HSLColor;
import 'package:quds_office_editor/quds_office_editor.dart';

part 'office_export.dart';
part 'office_colors.dart';
part 'word_preview.dart';
part 'sheet_preview.dart';
part 'sheet_distribution.dart';
part 'sheet_indicators.dart';
part 'chart_data.dart';
part 'viewer_workbook.dart';

// Scoped to the trusted sample harness. Quds flattens paragraphs on import.
// Compare against its own initial export so an actual edit always wins.
final _sources = Expando<_Source>();

class _Source {
  _Source(this.original, this.baseline, this.slides);
  final Uint8List original;
  final Uint8List baseline;
  final List<PmlSlide> slides;
}

Future<void> rememberSample(OfficeController editor, Uint8List input) async {
  _sources[editor] = _Source(
    input,
    await _serialize(editor),
    editor is SlideEditorController
        ? List.of(editor.presentation.slides)
        : const [],
  );
}

Future<Uint8List> saveSample(OfficeController editor) async {
  final output = await _serialize(editor);

  final source = _sources[editor]!;
  final slides = editor is SlideEditorController
      ? editor.presentation.slides
      : const <PmlSlide>[];
  if (slides.length != source.slides.length ||
      slides.indexed.any(
        (item) => !identical(item.$2, source.slides[item.$1]),
      )) {
    throw UnsupportedError('This test build cannot preserve reordered slides.');
  }
  return _mergeAsync(source.original, source.baseline, output);
}

// Keep controller objects out of the isolate closure.
Future<Uint8List> _mergeAsync(
  Uint8List original,
  Uint8List baseline,
  Uint8List output,
) => Isolate.run(() => _merge(original, baseline, output));

XmlElement _tree(XmlDocument doc) =>
    doc.root!.firstChild('cSld')!.firstChild('spTree')!;

String _key(XmlElement shape) {
  final props = shape.firstChild('nvSpPr')!.firstChild('cNvPr')!;
  return '${props.getAttribute('id')}:${props.getAttribute('name')}';
}

XmlElement? _runText(XmlElement shape) => shape
    .firstChild('txBody')
    ?.firstChild('p')
    ?.firstChild('r')
    ?.firstChild('t');

Never _unsupported(String part) => throw UnsupportedError(
  'Cannot safely save this edit ($part). The test build can only save supported edits without losing formatting.',
);

void _patch(XmlElement original, XmlElement base, XmlElement edited) {
  final text = _runText(edited)?.text;
  final previous = _runText(base);
  if (text != null && previous != null && previous.text != text) {
    final paragraphs = original.firstChild('txBody')?.childrenNamed('p') ?? [];
    final lines = text.split('\n');
    if (lines.length != paragraphs.length) _unsupported('paragraph count');
    for (final (i, p) in paragraphs.indexed) {
      final runs = p.childrenNamed('r');
      if (runs.length != 1 || runs.single.firstChild('t') == null) {
        _unsupported('mixed text styles');
      }
      runs.single.firstChild('t')!.text = lines[i];
    }
    previous.text = text;
  }
  XmlElement? offset(XmlElement shape) =>
      shape.firstChild('spPr')?.firstChild('xfrm')?.firstChild('off');
  for (final axis in ['x', 'y']) {
    final value = offset(edited)?.getAttribute(axis);
    if (value != null && value != offset(base)?.getAttribute(axis)) {
      if (offset(original) == null || offset(base) == null) {
        _unsupported('inherited position');
      }
      offset(original)!.setAttribute(axis, value);
      offset(base)!.setAttribute(axis, value);
    }
  }
}

String _markup(XmlElement? node) =>
    node == null ? '' : XmlDocument(root: node).toXmlString(declaration: false);

// Patch simple runs only when the original and both exports agree on the
// structure. Preserve unrelated run properties, list definitions and fields.
void _editParagraph(XmlElement source, XmlElement before, XmlElement after) {
  final oldRuns = before.childrenNamed('r');
  final newRuns = after.childrenNamed('r');
  final originals = source.childrenNamed('r');
  if (oldRuns.length != newRuns.length || originals.length != oldRuns.length) {
    _unsupported('changed text runs');
  }
  for (final (index, run) in oldRuns.indexed) {
    final old = run.firstChild('t');
    final next = newRuns[index].firstChild('t');
    if (old?.text == next?.text) continue;
    final texts = originals[index].childrenNamed('t');
    if (old == null ||
        next == null ||
        texts.length != 1 ||
        texts.single.text != old.text ||
        originals[index].firstChild('fldChar') != null) {
      _unsupported('complex Word text');
    }
    final value = next.text;
    texts.single.text = value;
    if (value.trim() != value) {
      texts.single.setAttribute('space', 'preserve', prefix: 'xml');
    }
    old.text = value;
  }
  final a = before.firstChild('pPr');
  final b = after.firstChild('pPr');
  if (a == null || b == null || _markup(a) == _markup(b)) return;
  XmlElement withoutDirection(XmlElement props) => props.copy()
    ..children.removeWhere(
      (n) => n is XmlElement && {'bidi', 'jc'}.contains(n.localName),
    );
  if (_markup(withoutDirection(a)) != _markup(withoutDirection(b))) {
    _unsupported('paragraph style');
  }
  final props =
      source.firstChild('pPr') ?? XmlElement(localName: 'pPr', prefix: 'w');
  if (props.parent == null) {
    source.children.insert(0, props..parent = source);
  }
  for (final name in ['bidi', 'jc']) {
    final next = b.firstChild(name);
    if (_markup(a.firstChild(name)) == _markup(next)) continue;
    final existing = props.firstChild(name);
    final later = {
      'rPr',
      'sectPr',
      'pPrChange',
      'outlineLvl',
      if (name == 'bidi') ...['spacing', 'ind', 'jc'],
    };
    final position = props.children.indexWhere(
      (n) => n == existing || (n is XmlElement && later.contains(n.localName)),
    );
    if (existing != null) props.children.remove(existing);
    if (next != null) {
      props.children.insert(
        position < 0 ? props.children.length : position,
        next.copy()..parent = props,
      );
    }
  }
  before.children[before.children.indexOf(a)] = b.copy()..parent = before;
}

// The engine's DOM skips whitespace-only first children, even for
// <w:t xml:space="preserve"> </w:t>. Restore text nodes in document order.
XmlDocument _wordXml(String source) {
  final doc = XmlDocument.parse(source);
  final root = doc.root;
  if (root == null) return doc;
  final pending = [root];
  final reader = XmlPullReader(source);
  XmlElement? text;
  while (reader.next()) {
    if (reader.eventType == XmlEventType.startElement) {
      if (pending.isEmpty) throw const FormatException('Word XML mismatch');
      final node = pending.removeLast();
      if (node.localName != reader.localName) {
        throw const FormatException('Word XML mismatch');
      }
      pending.addAll(node.childElements.toList().reversed);
      text =
          const {
            't',
            'delText',
            'instrText',
            'delInstrText',
          }.contains(node.localName)
          ? node
          : null;
    } else if (reader.eventType == XmlEventType.characters &&
        text != null &&
        text.children.isEmpty &&
        reader.isWhitespace) {
      text.addText(reader.text);
    } else {
      text = null;
    }
  }
  return doc;
}

// Literal newlines in XML attributes become spaces when Word reads the file.
// Preserve drawing descriptions and other multiline attributes as references.
String _wordMarkup(XmlDocument doc) {
  final xml = doc.toXmlString();
  return xml.replaceAllMapped(
    RegExp(r'<!--[\s\S]*?-->|<!\[CDATA\[[\s\S]*?\]\]>|<[a-zA-Z_][^<>]*>'),
    (tag) {
      final raw = tag[0]!;
      if (raw.startsWith('<!')) return raw;
      return raw
          .replaceAll('\r', '&#13;')
          .replaceAll('\n', '&#10;')
          .replaceAll('\t', '&#9;');
    },
  );
}

// Copy new paragraphs before the final section properties. Keep the original
// styles and numbering definitions, including inherited list references.
void _word(XmlDocument doc, XmlDocument base, XmlDocument edited) {
  XmlElement body(XmlDocument d) => d.root!.firstChild('body')!;
  final source = body(doc);
  final previous = body(base);
  final current = body(edited);
  final old = previous.childrenNamed('p');
  final updated = current.childrenNamed('p');
  final originals = source.childrenNamed('p');
  if (updated.length < old.length) _unsupported('paragraph removal');
  for (final (i, p) in old.indexed) {
    if (_markup(p) == _markup(updated[i])) continue;
    if (originals.length != old.length) _unsupported('paragraph mapping');
    _editParagraph(originals[i], p, updated[i]);
  }
  final additions = current
      .childrenNamed('p')
      .skip(previous.childrenNamed('p').length);
  for (final p in additions) {
    if (p.firstChild('pPr')?.firstChild('numPr') != null) {
      _unsupported('new numbered list');
    }
    for (final target in [source, previous]) {
      final section = target.firstChild('sectPr');
      final index = section == null
          ? target.children.length
          : target.children.indexOf(section);
      target.children.insert(index, p.copy()..parent = target);
    }
  }
}

// Quds materializes visible blank cells while painting. Ignore only new
// coordinate-only placeholders in the generated comparison, never source XML.
void _ignoreViewportCells(XmlDocument baseline, XmlDocument output) {
  final rows = baseline.root!.firstChild('sheetData')!.childrenNamed('row');
  final knownRows = {for (final row in rows) row.getAttribute('r')};
  final knownCells = {
    for (final row in rows)
      for (final cell in row.childrenNamed('c')) cell.getAttribute('r'),
  };
  bool placeholder(XmlElement node, Set<String?> known) {
    final ref = node.getAttribute('r');
    return ref != null &&
        !known.contains(ref) &&
        node.attributes.length == 1 &&
        node.children.isEmpty;
  }

  final data = output.root!.firstChild('sheetData')!;
  for (final row in data.childrenNamed('row')) {
    row.children.removeWhere(
      (node) =>
          node is XmlElement &&
          node.localName == 'c' &&
          placeholder(node, knownCells),
    );
  }
  data.children.removeWhere(
    (node) =>
        node is XmlElement &&
        node.localName == 'row' &&
        placeholder(node, knownRows),
  );
}

// Only transfer numeric values and calculated caches. Style indexes refer
// to the original workbook's styles.xml, never the regenerated style table.
Map<String, (num, num)> _sheet(
  XmlDocument doc,
  XmlDocument base,
  XmlDocument edited,
) {
  final numeric = <String, (num, num)>{};
  Map<String, XmlElement> cells(XmlDocument d) => {
    for (final row in d.root!.firstChild('sheetData')!.childrenNamed('row'))
      for (final c in row.childrenNamed('c')) c.getAttribute('r')!: c,
  };
  final original = cells(doc);
  final previous = cells(base);
  for (final entry in cells(edited).entries) {
    final prior = previous[entry.key];
    final target = original[entry.key];
    final next = entry.value.firstChild('v')?.text;
    if (next == prior?.firstChild('v')?.text) continue;
    if (prior == null ||
        target == null ||
        next == null ||
        num.tryParse(next)?.isFinite != true ||
        (target.getAttribute('t') ?? 'n') != 'n' ||
        target.firstChild('v') == null ||
        prior.firstChild('v') == null) {
      _unsupported('cell ${entry.key}');
    }
    final old = num.tryParse(target.firstChild('v')!.text);
    if (old != null &&
        old.isFinite &&
        old == num.tryParse(prior.firstChild('v')!.text)) {
      numeric[entry.key] = (old, num.parse(next));
    }
    target.firstChild('v')!.text = next;
    prior.firstChild('v')!.text = next;
  }
  return numeric;
}

// Apply only recognized differences to the original package. The normalized
// baseline must match the edited export after accounting for every edit.
Uint8List _merge(Uint8List input, Uint8List baseline, Uint8List output) {
  final original = ZipReader.fromBytes(input);
  final initial = ZipReader.fromBytes(baseline);
  final saved = ZipReader.fromBytes(output);
  final changes = <String, Uint8List>{};
  if (!setEquals(initial.fileNames.toSet(), saved.fileNames.toSet())) {
    _unsupported('package parts');
  }
  final sheetEdits = <String, Map<String, (num, num)>>{};
  bool chart(String path) =>
      RegExp(r'^xl/charts/chart[0-9]+\.xml$').hasMatch(path);
  for (final path in [
    ...saved.fileNames.where((p) => !chart(p)),
    ...saved.fileNames.where(chart),
  ]) {
    final before = initial.read(path);
    final after = saved.read(path);
    if (listEquals(before, after)) continue;
    // Keep original document metadata instead of the generated save time.
    if (path == 'docProps/core.xml') continue;
    if (!original.contains(path) || !path.endsWith('.xml')) {
      _unsupported(path);
    }
    final word = path == 'word/document.xml';
    final parse = word ? _wordXml : XmlDocument.parse;
    final doc = parse(utf8.decode(original.read(path)));
    final base = parse(utf8.decode(before));
    final edited = parse(utf8.decode(after));
    if (path == 'word/document.xml') {
      _word(doc, base, edited);
    } else if (RegExp(r'^xl/worksheets/sheet[0-9]+\.xml$').hasMatch(path)) {
      _ignoreViewportCells(base, edited);
      if (base.toXmlString() == edited.toXmlString()) continue;
      sheetEdits[path] = _sheet(doc, base, edited);
    } else if (chart(path)) {
      XmlElement? read(String name) =>
          XmlDocument.parse(utf8.decode(original.read(name))).root;
      _syncChart(doc, base, edited, _sheetPaths(read), sheetEdits);
    } else if (RegExp(r'^ppt/slides/slide[0-9]+\.xml$').hasMatch(path)) {
      Map<String, XmlElement> index(XmlDocument d) => {
        for (final shape in _tree(d).childrenNamed('sp')) _key(shape): shape,
      };
      final sourceShapes = index(doc);
      final baselineShapes = index(base);
      for (final shape in _tree(edited).childrenNamed('sp')) {
        final key = _key(shape);
        final old = sourceShapes[key];
        final prior = baselineShapes[key];
        if (old == null || prior == null) _unsupported('shape identity');
        _patch(old, prior, shape);
      }
    } else {
      _unsupported(path);
    }
    if (base.toXmlString() != edited.toXmlString()) _unsupported(path);
    changes[path] = utf8.encode(word ? _wordMarkup(doc) : doc.toXmlString());
  }
  if (changes.isEmpty) return input;
  final writer = ZipWriter();
  for (final path in original.fileNames) {
    writer.addFile(path, changes[path] ?? original.read(path));
  }
  return writer.close();
}
