part of 'sample_preservation.dart';

// Chart series use simple local A1 ranges when available. Never evaluate links,
// names or chart formulas. Cached points are only a saved snapshot.
class ChartSeriesData {
  ChartSeriesData._(
    this.title,
    this.name,
    this.kind,
    this._values,
    this._labels,
  );
  final String title, name, kind;
  final _Points _values, _labels;

  ({bool cached, List<(String, num)> bars}) points(SmlWorkbook book) {
    final values = _values.live(book);
    final labels = _labels.live(book);
    final bars = <(String, num)>[];
    for (final item in (values ?? _values.cache).entries) {
      final n = num.tryParse(item.value);
      if (n == null || !n.isFinite) continue;
      final label = (labels ?? _labels.cache)[item.key];
      bars.add((
        label == null || label.isEmpty ? '#${item.key + 1}' : label,
        n,
      ));
    }
    return (
      cached: values == null || labels == null && _labels.cache.isNotEmpty,
      bars: bars,
    );
  }
}

class _Points {
  final cache = <int, String>{};
  String? reference;
  _Points(XmlElement? source) {
    if (source == null) return;
    final data = source.childElements.firstOrNull;
    reference = data?.firstChild('f')?.text;
    final saved =
        data?.firstChild('numCache') ?? data?.firstChild('strCache') ?? data;
    for (final pt in saved?.childrenNamed('pt') ?? <XmlElement>[]) {
      final i = int.tryParse(pt.getAttribute('idx') ?? '');
      final text = pt.firstChild('v')?.text;
      if (i != null && i >= 0 && text != null) cache[i] = text;
      if (cache.length > 1000) {
        cache.clear();
        break;
      }
    }
  }
  static (String, SmlRange)? link(String? formula) {
    if (formula == null || formula.length > 180) return null;
    final sep = formula.lastIndexOf('!');
    if (sep < 1) return null;
    var name = formula.substring(0, sep);
    if (name.startsWith("'") && name.endsWith("'") && name.length > 1) {
      name = name.substring(1, name.length - 1).replaceAll("''", "'");
    }
    final ref = formula.substring(sep + 1);
    if (!RegExp(
      r'^\$?[A-Z]{1,3}\$?[1-9]\d{0,6}(:\$?[A-Z]{1,3}\$?[1-9]\d{0,6})?$',
    ).hasMatch(ref)) {
      return null;
    }
    final range = SmlRange.parse(ref);
    if (range.start.row > range.end.row || range.start.col > range.end.col) {
      return null;
    }
    if (range.minCol != range.maxCol && range.minRow != range.maxRow) {
      return null;
    }
    if (range.maxCol - range.minCol >= 1000 ||
        range.maxRow - range.minRow >= 1000) {
      return null;
    }
    return (name, range);
  }

  Map<int, String>? live(SmlWorkbook book) {
    final address = link(reference);
    if (address == null) return null;
    final (name, range) = address;
    final sheet = book.sheets.where((s) => s.name == name).firstOrNull;
    if (sheet == null) return null;
    return {
      for (final (i, cell) in range.cells.indexed)
        i: sheet.cellOrNull(cell)?.asString ?? '',
    };
  }
}

// Generated charts use literals. Transfer only numeric cache changes that
// exactly match a verified worksheet edit at the source series coordinate.
void _syncChart(
  XmlDocument source,
  XmlDocument before,
  XmlDocument after,
  Map<String, String> sheets,
  Map<String, Map<String, (num, num)>> edits,
) {
  List<XmlElement> series(XmlDocument doc) => [
    for (final group
        in doc.root!.firstChild('chart')!.firstChild('plotArea')!.childElements)
      ...group.childrenNamed('ser'),
  ];
  final original = series(source);
  final previous = series(before);
  final updated = series(after);
  if (original.length != 1 || previous.length != 1 || updated.length != 1) {
    _unsupported('chart series');
  }
  final ref = original.single.firstChild('val')?.firstChild('numRef');
  final link = _Points.link(ref?.firstChild('f')?.text);
  if (link == null) _unsupported('chart range');
  final (name, range) = link;
  final cells = range.cells.toList();
  final changes = edits[sheets[name]];
  List<XmlElement> literal(XmlElement ser) =>
      ser.firstChild('val')?.firstChild('numLit')?.childrenNamed('pt') ?? [];
  final cached = ref?.firstChild('numCache')?.childrenNamed('pt') ?? [];
  final old = literal(previous.single), next = literal(updated.single);
  if ([old, next, cached].any((points) => points.length != cells.length)) {
    _unsupported('chart points');
  }
  for (final (i, cell) in cells.indexed) {
    XmlElement value(XmlElement pt) {
      if (pt.getAttribute('idx') != '$i') _unsupported('chart point order');
      return pt.firstChild('v') ?? _unsupported('chart value');
    }

    final a = value(old[i]), b = value(next[i]), target = value(cached[i]);
    if (a.text == b.text) continue;
    final edit = changes?[cell.a1];
    if (edit == null ||
        num.tryParse(a.text) != edit.$1 ||
        num.tryParse(target.text) != edit.$1 ||
        num.tryParse(b.text) != edit.$2) {
      _unsupported('unmatched chart change');
    }
    target.text = b.text;
    a.text = b.text;
  }
}

Iterable<ChartSeriesData> _series(XmlElement chart) sync* {
  final title = chart.firstChild('title')?.firstChild('tx');
  final rich = title?.firstChild('rich');
  final heading =
      rich
          ?.childrenNamed('p')
          .map(
            (p) => p
                .childrenNamed('r')
                .map((r) => r.firstChild('t')?.text ?? '')
                .join(),
          )
          .join(' ') ??
      title
          ?.firstChild('strRef')
          ?.firstChild('strCache')
          ?.firstChild('pt')
          ?.firstChild('v')
          ?.text ??
      '';
  final plot = chart.firstChild('plotArea');
  if (plot == null) return;
  for (final group in plot.childElements) {
    for (final series in group.childrenNamed('ser')) {
      final value = series.firstChild('val') ?? series.firstChild('yVal');
      if (value == null) continue;
      final tx = series.firstChild('tx');
      final name =
          tx?.firstChild('v')?.text ??
          tx
              ?.firstChild('strRef')
              ?.firstChild('strCache')
              ?.firstChild('pt')
              ?.firstChild('v')
              ?.text ??
          '';
      yield ChartSeriesData._(
        heading,
        name,
        group.localName == 'barChart' &&
                group.firstChild('barDir')?.getAttribute('val') == 'col'
            ? 'columnChart'
            : group.localName,
        _Points(value),
        _Points(series.firstChild('cat') ?? series.firstChild('xVal')),
      );
    }
  }
}
