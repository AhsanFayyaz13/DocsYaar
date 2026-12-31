part of 'sample_preservation.dart';

// A view of visible cells, never a change to the workbook used for saving.
class PreviewBook extends SheetEditorController {
  final _views = Expando<_StyledSheet>();
  List<ChartSeriesData> charts = const [];

  Future<void> preparePreview(Uint8List input) async {
    final metadata = await _previewData(input);
    charts = metadata.charts;
    for (final sheet in workbook.sheets) {
      final rules = metadata.rules[sheet.name];
      if (rules != null && rules.isNotEmpty) {
        _views[sheet] = _StyledSheet(sheet, rules);
      }
    }
  }

  @override
  SmlWorksheet get sheet {
    final original = super.sheet;
    return mode == OfficeInteractionMode.viewing
        ? _views[original] ?? original
        : original;
  }
}

class _StyledSheet extends SmlWorksheet {
  _StyledSheet(SmlWorksheet s, this.rules)
    : super(
        name: s.name,
        sheetId: s.sheetId,
        rightToLeft: s.rightToLeft,
        rows: s.rows,
        drawings: s.drawings,
        columnWidths: s.columnWidths,
        rowHeights: s.rowHeights,
        merges: s.merges,
        freezeCols: s.freezeCols,
        freezeRows: s.freezeRows,
        validations: s.validations,
        autoFilter: s.autoFilter,
        protection: s.protection,
        comments: s.comments,
        tables: s.tables,
        pivots: s.pivots,
        sparklines: s.sparklines,
        conditionalFormats: s.conditionalFormats,
        printArea: s.printArea,
        printTitleRows: s.printTitleRows,
        printTitleCols: s.printTitleCols,
        headerFooter: s.headerFooter,
      );
  final List<_Rule> rules;

  @override
  SmlCell cell(SmlCellRef ref) => cellOrNull(ref) ?? SmlCell(ref: ref);

  @override
  SmlCell? cellOrNull(SmlCellRef ref) {
    final source = super.cellOrNull(ref);
    if (source == null || source.value == null) return source;
    String? fill, ink;
    bool? bold;
    for (final rule in rules) {
      if (!rule.applies(source, super.cellOrNull)) continue;
      fill ??= rule.style.fill;
      ink ??= rule.style.ink;
      bold ??= rule.style.bold;
      if (rule.stop) break;
    }
    if (fill == null && ink == null && bold == null) return source;
    return SmlCell(
      ref: source.ref,
      type: source.type,
      value: source.value,
      formula: source.formula,
      styleIndex: source.styleIndex,
      horizontalAlign: source.horizontalAlign,
      fillRgb: fill ?? source.fillRgb,
      fontRgb: ink ?? source.fontRgb,
      fontBold: bold ?? source.fontBold,
      fontSize: source.fontSize,
      borderRgb: source.borderRgb,
      borderWidth: source.borderWidth,
      locked: source.locked,
    );
  }
}

typedef _Style = ({String? fill, String? ink, bool? bold});

typedef _Reference = ({int col, int row, bool fixedCol, bool fixedRow});

final _comparison = RegExp(
  r'^=?\s*(\$?)([A-Za-z]{1,3})(\$?)([1-9]\d{0,6})\s*(<=|>=|<>|=|<|>)\s*([+-]?(?:\d+\.?\d*|\.\d+))$',
);

class _Rule {
  _Rule(
    this.ranges,
    this.style,
    this.priority,
    this.stop,
    this.op,
    this.text,
    this.bounds,
    this.reference,
  );
  final List<SmlRange> ranges;
  final _Style style;
  final int priority;
  final bool stop;
  final String op, text;
  final List<double> bounds;

  final _Reference? reference;

  bool applies(SmlCell cell, SmlCell? Function(SmlCellRef) lookup) {
    if (!ranges.any((r) => r.containsRef(cell.ref))) return false;
    if (text.isNotEmpty) {
      final value = cell.asString.toLowerCase();
      return switch (op) {
        'containsText' => value.contains(text),
        'notContainsText' => !value.contains(text),
        'beginsWith' => value.startsWith(text),
        'endsWith' => value.endsWith(text),
        _ => false,
      };
    }
    final ref = reference;
    final n = ref == null
        ? cell.value
        : lookup(
            SmlCellRef(
              ref.col + (ref.fixedCol ? 0 : cell.ref.col),
              ref.row + (ref.fixedRow ? 0 : cell.ref.row),
            ),
          )?.value;
    if (n is! num || !n.isFinite || bounds.isEmpty) return false;
    final a = bounds.first;
    return switch (op) {
      'lessThan' => n < a,
      'lessThanOrEqual' => n <= a,
      'greaterThan' => n > a,
      'greaterThanOrEqual' => n >= a,
      'equal' => n == a,
      'notEqual' => n != a,
      'between' => bounds.length == 2 && n >= a && n <= bounds.last,
      'notBetween' => bounds.length == 2 && (n < a || n > bounds.last),
      _ => false,
    };
  }
}

typedef _Metadata = ({
  Map<String, List<_Rule>> rules,
  List<ChartSeriesData> charts,
});

Future<_Metadata> _previewData(Uint8List bytes) => Isolate.run(() {
  final rules = <String, List<_Rule>>{};
  final charts = <ChartSeriesData>[];
  final package = _Package(bytes);
  final parts = package.zip.fileNames.toSet();
  XmlElement? read(String path) {
    if (!parts.contains(path)) return null;
    final data = package.zip.read(path);
    if (data.length > 4 * 1024 * 1024) return null;
    final xml = utf8.decode(data);
    if (path.startsWith('xl/worksheets/') &&
        !xml.contains('conditionalFormatting')) {
      return null;
    }
    return XmlDocument.parse(xml).root;
  }

  // Optional chart caches and formatting must not block the ordinary reader.
  for (final path
      in parts
          .where((p) => p.startsWith('xl/charts/') && p.endsWith('.xml'))
          .take(32)) {
    try {
      final chart = read(path)?.firstChild('chart');
      if (chart != null) charts.addAll(_series(chart).take(64 - charts.length));
      if (charts.length >= 64) break;
    } on Exception {
      continue;
    }
  }
  try {
    final dxfs = read('xl/styles.xml')
        ?.firstChild('dxfs')
        ?.childrenNamed('dxf');
    if (dxfs != null && dxfs.isNotEmpty) {
      final theme = parts.contains('xl/theme/theme1.xml')
          ? SmlStyleSheet.parseTheme(
              utf8.decode(package.zip.read('xl/theme/theme1.xml')),
            )
          : <String>[];
      final styles = dxfs.take(4096).map((d) => _style(d, theme)).toList();
      for (final entry in _sheetPaths(read).entries) {
        final root = read(entry.value);
        if (root != null) rules[entry.key] = _rules(root, styles);
      }
    }
  } on Exception {
    /* Keep any previews already read. */
  }
  return (rules: rules, charts: charts);
});

Map<String, String> _sheetPaths(XmlElement? Function(String) read) {
  final result = <String, String>{};
  final rels = read('xl/_rels/workbook.xml.rels');
  final paths = {
    for (final rel in rels?.childElements ?? <XmlElement>[])
      if (rel.getAttribute('TargetMode') != 'External')
        rel.getAttribute('Id'): rel.getAttribute('Target'),
  };
  final sheets = read('xl/workbook.xml')?.firstChild('sheets');
  for (final sheet in sheets?.childElements ?? <XmlElement>[]) {
    final target = paths[sheet.getAttribute('id')];
    final name = sheet.getAttribute('name');
    if (target == null || name == null) continue;
    final path = target.startsWith('/') ? target.substring(1) : 'xl/$target';
    if (!path.startsWith('xl/worksheets/')) continue;
    result[name] = path;
  }
  return result;
}

_Style _style(XmlElement d, List<String> theme) {
  String? rgb(XmlElement? color) {
    if (color == null) return null;
    final value = SmlStyleSheet.resolveColor(
      rgb: color.getAttribute('rgb'),
      theme: color.getAttribute('theme'),
      indexed: color.getAttribute('indexed'),
      themeColors: theme,
    );
    if (!_rgb.hasMatch(value)) return null;
    final tint = double.tryParse(color.getAttribute('tint') ?? '');
    return tint != null && tint.abs() <= 1 ? _tint(value, tint) : value;
  }

  final pattern = d.firstChild('fill')?.firstChild('patternFill');
  final font = d.firstChild('font');
  final bold = font?.firstChild('b');
  return (
    fill:
        rgb(pattern?.firstChild('fgColor')) ??
        rgb(pattern?.firstChild('bgColor')),
    ink: rgb(font?.firstChild('color')),
    bold: bold == null
        ? null
        : !const {'0', 'false'}.contains(bold.getAttribute('val')),
  );
}

List<_Rule> _rules(XmlElement root, List<_Style> styles) {
  final rules = <_Rule>[];
  for (final group in root.childrenNamed('conditionalFormatting')) {
    final refs = (group.getAttribute('sqref') ?? '').trim().split(
      RegExp(r'\s+'),
    );
    final ranges = <SmlRange>[];
    for (final ref in refs.take(64)) {
      if (ref.length > 32) continue;
      try {
        ranges.add(SmlRange.parse(ref));
      } on FormatException {
        continue;
      }
    }
    if (ranges.isEmpty) continue;
    for (final rule in group.childrenNamed('cfRule')) {
      final id = int.tryParse(rule.getAttribute('dxfId') ?? '');
      if (id == null || id < 0 || id >= styles.length) continue;
      final type = rule.getAttribute('type') ?? '';
      final text = (rule.getAttribute('text') ?? '').toLowerCase();
      _Reference? reference;
      var op = type == 'cellIs'
          ? rule.getAttribute('operator') ?? 'equal'
          : type;
      final bounds = <double>[];
      if (type == 'expression') {
        // Accept one A1 comparison only. Never run arbitrary workbook formulas.
        final formula = rule.firstChild('formula')?.text.trim();
        if (formula == null || formula.length > 96 || ranges.length != 1) {
          continue;
        }
        final m = _comparison.firstMatch(formula);
        if (m == null) continue;
        final threshold = double.tryParse(m[6]!);
        if (threshold == null || !threshold.isFinite) continue;
        final target = SmlCellRef.parse(m[2]! + m[4]!);
        final anchor = ranges.first.start;
        final fixedCol = m[1]!.isNotEmpty;
        final fixedRow = m[3]!.isNotEmpty;
        reference = (
          col: target.col - (fixedCol ? 0 : anchor.col),
          row: target.row - (fixedRow ? 0 : anchor.row),
          fixedCol: fixedCol,
          fixedRow: fixedRow,
        );
        op = const {
          '<': 'lessThan',
          '<=': 'lessThanOrEqual',
          '>': 'greaterThan',
          '>=': 'greaterThanOrEqual',
          '=': 'equal',
          '<>': 'notEqual',
        }[m[5]]!;
        bounds.add(threshold);
      } else if (type == 'cellIs') {
        final formulas = rule.childrenNamed('formula');
        for (final f in formulas) {
          final n = double.tryParse(f.text);
          if (n != null && n.isFinite) bounds.add(n);
        }
        if (bounds.length != formulas.length || bounds.isEmpty) continue;
      } else if (text.isEmpty) {
        continue;
      }
      rules.add(
        _Rule(
          ranges,
          styles[id],
          int.tryParse(rule.getAttribute('priority') ?? '') ?? 65536,
          const {'true', '1'}.contains(rule.getAttribute('stopIfTrue')),
          op,
          text,
          bounds,
          reference,
        ),
      );
      if (rules.length > 256) return [];
    }
  }
  return rules..sort((a, b) => a.priority.compareTo(b.priority));
}
