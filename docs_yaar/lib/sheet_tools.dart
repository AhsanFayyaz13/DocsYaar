part of 'main.dart';

class SheetTabs extends StatelessWidget {
  const SheetTabs(this.book, {super.key, required this.onMoved});
  final SheetEditorController book;
  final VoidCallback onMoved;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: book,
    builder: (context, _) {
      final active = book.activeSheetIndex;
      final sheets = book.workbook.sheets;
      void go(int i) {
        if (i == active) return;
        finishInput(book);
        book.setActiveSheet(i);
        onMoved();
      }

      return SizedBox(
        height: 44,
        child: Row(
          children: [
            if (book case PreviewBook preview
                when preview.charts.isNotEmpty &&
                    preview.mode == OfficeInteractionMode.viewing)
              IconButton(
                tooltip: context.tr('Chart data'),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  showDragHandle: true,
                  useSafeArea: true,
                  isScrollControlled: true,
                  builder: (_) => _ChartPanel(preview),
                ),
                icon: const Icon(Icons.bar_chart_rounded),
              ),
            if (sheets.length > 1)
              IconButton(
                tooltip: context.tr('Previous'),
                onPressed: active > 0 ? () => go(active - 1) : null,
                icon: const Icon(Icons.chevron_left),
              ),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (i, sheet) in sheets.indexed)
                      _SheetTab(
                        key: ObjectKey(sheet),
                        name: sheet.name,
                        active: i == active,
                        select: () => go(i),
                      ),
                  ],
                ),
              ),
            ),
            if (sheets.length > 1)
              IconButton(
                tooltip: context.tr('Next'),
                onPressed: active + 1 < sheets.length
                    ? () => go(active + 1)
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
          ],
        ),
      );
    },
  );
}

class _ChartPanel extends StatefulWidget {
  const _ChartPanel(this.book);
  final PreviewBook book;
  @override
  State<_ChartPanel> createState() => _ChartPanelState();
}

class _ChartPanelState extends State<_ChartPanel> {
  int current = 0;
  bool graph = false;
  @override
  Widget build(BuildContext context) {
    final charts = widget.book.charts;
    final series = charts[current];
    final data = series.points(widget.book.workbook);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final supported =
        data.bars.isNotEmpty &&
        switch (series.kind) {
          'columnChart' || 'lineChart' => true,
          'pieChart' || 'doughnutChart' =>
            data.bars.every((p) => p.$2 >= 0) && data.bars.any((p) => p.$2 > 0),
          _ => false,
        };
    final min = data.bars.fold<num>(0, (m, p) => p.$2 < m ? p.$2 : m);
    final max = data.bars.fold<num>(0, (m, p) => p.$2 > m ? p.$2 : m);
    final extent = max.abs() > min.abs() ? max.abs() : min.abs();
    final scale = extent == 0 ? 1 : extent;
    final span = (max / scale - min / scale).clamp(1.0, 2.0);
    final zero = -min / scale / span;
    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: .75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  if (charts.length > 1)
                    IconButton(
                      tooltip: context.tr('Previous'),
                      onPressed: current == 0
                          ? null
                          : () => setState(() => current--),
                      icon: const Icon(Icons.chevron_left),
                    ),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          series.title.isEmpty
                              ? context.tr('Chart data')
                              : series.title,
                          style: theme.textTheme.titleLarge,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                        if (series.name.isNotEmpty)
                          Text(
                            series.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        Text(
                          '${context.tr(data.cached ? 'Saved values' : 'Workbook values')}  ·  ${current + 1} / ${charts.length}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (charts.length > 1)
                    IconButton(
                      tooltip: context.tr('Next'),
                      onPressed: current + 1 >= charts.length
                          ? null
                          : () => setState(() => current++),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  if (supported)
                    IconButton(
                      tooltip: context.tr(graph ? 'Chart data' : 'Show graph'),
                      icon: Icon(
                        graph ? Icons.list : Icons.insert_chart_outlined,
                      ),
                      onPressed: () => setState(() => graph = !graph),
                    ),
                  const CloseButton(),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: graph && supported
                  ? _SeriesGraph(series.kind, data.bars, key: ValueKey(current))
                  : data.bars.isEmpty
                  ? Center(child: Text(context.tr('No chart values available')))
                  : ListView.builder(
                      key: ValueKey(current),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: data.bars.length,
                      itemBuilder: (_, i) {
                        final (label, value) = data.bars[i];
                        final delta = value / scale / span;
                        final color = value < 0 ? colors.error : colors.primary;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      label,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: SelectableText(
                                      value.toString().replaceFirst(
                                        RegExp(r'\.0$'),
                                        '',
                                      ),
                                      style: TextStyle(
                                        color: color,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              LayoutBuilder(
                                builder: (_, box) => SizedBox(
                                  height: 14,
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: ColoredBox(
                                          color: colors.surfaceContainerHighest,
                                        ),
                                      ),
                                      Positioned(
                                        left:
                                            box.maxWidth *
                                            (delta < 0 ? zero + delta : zero),
                                        width: box.maxWidth * delta.abs(),
                                        top: 2,
                                        bottom: 2,
                                        child: ColoredBox(color: color),
                                      ),
                                      if (min < 0 && max > 0)
                                        Positioned(
                                          left: box.maxWidth * zero,
                                          top: 0,
                                          bottom: 0,
                                          width: 1,
                                          child: ColoredBox(
                                            color: colors.outline,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetTab extends StatefulWidget {
  const _SheetTab({
    super.key,
    required this.name,
    required this.active,
    required this.select,
  });
  final String name;
  final bool active;
  final VoidCallback select;
  @override
  State<_SheetTab> createState() => _SheetTabState();
}

class _SheetTabState extends State<_SheetTab> {
  void reveal() {
    if (widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Scrollable.ensureVisible(context, alignment: .5);
      });
    }
  }

  @override
  void initState() {
    super.initState();
    reveal();
  }

  @override
  void didUpdateWidget(_SheetTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active) reveal();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    selected: widget.active,
    child: TextButton(
      style: TextButton.styleFrom(
        backgroundColor: widget.active
            ? Theme.of(context).colorScheme.secondaryContainer
            : null,
      ),
      onPressed: widget.select,
      child: Text(widget.name),
    ),
  );
}

extension _SheetTools on _Tools {
  Future<void> editRange(SheetEditorController s) async {
    finishInput(s);
    final value = await prompt(
      'Select range',
      value: s.selectionAddress,
      hint: 'B3:D6',
    );
    if (value == null || !context.mounted) return;
    try {
      final range = SmlRange.parse(value.trim().toUpperCase());
      if (range.minRow < 0 ||
          range.minCol < 0 ||
          range.maxRow >= 1048576 ||
          range.maxCol >= 16384) {
        throw const FormatException();
      }
      s.selection
        ..selectCell(range.start)
        ..extendTo(range.end);
      s.ensureCellVisible();
      s.refresh();
      onMoved();
    } on FormatException {
      message('Invalid range');
    }
  }

  Future<void> formula(SheetEditorController s, [String? fn]) async {
    final text = s.formulaBarText;
    final value = await prompt(
      'Value or formula',
      value: fn != null
          ? '=$fn()'
          : s.sheet.cell(s.activeCell).formula != null && !text.startsWith('=')
          ? '=$text'
          : text,
      hint: '=SUM(B3:B5)',
    );
    if (value == null || !context.mounted) return;
    if (s.cellEditor.editing) s.cancelCellEdit();
    s.beginCellEdit(initial: value);
    if (s.cellEditor.editing) s.commitCellEdit();
    if (s.lastValidationError != null) message(s.lastValidationError!);
  }

  Widget formulaBar(SheetEditorController s) => SizedBox(
    height: 42,
    child: Row(
      children: [
        TextButton(
          onPressed: () => editRange(s),
          child: Text(s.selectionAddress),
        ),
        menu('Functions', Icons.functions, {
          for (final fn in [
            'SUM',
            'AVERAGE',
            'MIN',
            'MAX',
            'COUNT',
            'COUNTA',
            'IF',
            'ROUND',
            'SUMIF',
            'COUNTIF',
            'VLOOKUP',
          ])
            fn: fn,
        }, (fn) => formula(s, fn)),
        Expanded(
          child: InkWell(
            onTap: () => formula(s),
            child: Container(
              alignment: AlignmentDirectional.centerStart,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              child: Text(
                s.formulaBarText.isEmpty
                    ? context.tr('Value or formula')
                    : s.formulaBarText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        ),
        button('Edit cell', Icons.edit_outlined, () => formula(s)),
      ],
    ),
  );

  List<Widget> sheet(SheetEditorController s) {
    void apply(VoidCallback fn) {
      finishInput(s);
      final r = s.selection.range;
      if (s.sheet.protection?.enabled == true) {
        message('Protected sheet');
        return;
      }
      if ((r.maxCol - r.minCol + 1) * (r.maxRow - r.minRow + 1) > 10000) {
        message('Select up to 10,000 cells');
        return;
      }
      fn();
      s.refresh();
      changed();
    }

    return [
      button('Select range', Icons.select_all, () => editRange(s)),
      menu('Number format', Icons.numbers, {
        'General': 0,
        '0': 1,
        '0.00': 2,
        '#,##0': 3,
        '#,##0.00': 4,
        '0%': 9,
        '0.00%': 10,
        'Date': 14,
      }, (id) => apply(() => formatCells(s, id))),
      menu(
        'Fill colour',
        Icons.format_color_fill,
        _palette,
        (color) => apply(() => s.setSelectionFillRgb(color)),
      ),
      menu(
        'Text colour',
        Icons.format_color_text,
        _palette,
        (color) => apply(() => s.setSelectionFontRgb(color)),
      ),
      menu('Freeze panes', Icons.view_week_outlined, {
        'First row': s.freezeTopRow,
        'First column': s.freezeFirstColumn,
        'At selection': s.freezePanesFromSelection,
        'Unfreeze': s.unfreezePanes,
      }, (fn) => apply(fn)),
      button(
        'Merge or unmerge',
        Icons.merge_type,
        () => apply(s.toggleMergeAndCenter),
      ),
      menu('Sort by first column', Icons.sort_by_alpha, {
        'Ascending': true,
        'Descending': false,
      }, (up) => apply(() => s.sortSelection(ascending: up))),
      button('Filter', Icons.filter_alt_outlined, () async {
        final text = await prompt('Hide value in first column');
        if (!context.mounted || text == null || text.isEmpty) return;
        apply(() {
          s.clearFilter();
          s.filterSelection(hide: {text});
        });
      }),
      button(
        'Clear filter',
        Icons.filter_alt_off_outlined,
        () => apply(s.clearFilter),
      ),
    ];
  }
}

// Allocate new formats so other cells sharing the old style are unaffected.
void formatCells(SheetEditorController book, int id) {
  final styles = book.workbook.styles ??= SmlStyleSheet();
  final before = <SmlCell, int>{};
  final mapped = <int, int>{};
  for (final ref in book.selection.range.cells) {
    final cell = book.sheet.cell(ref);
    final old = cell.styleIndex;
    before[cell] = old;
    mapped.putIfAbsent(old, () {
      final index = styles.cellXfsNumFmt.length;
      styles.cellXfsNumFmt.add(id);
      styles.cellXfsAlign.add(
        styles.cellXfsAlign.elementAtOrNull(old) ?? SmlHAlign.general,
      );
      styles.cellXfsFillId.add(styles.cellXfsFillId.elementAtOrNull(old) ?? 0);
      styles.cellXfsFontId.add(styles.cellXfsFontId.elementAtOrNull(old) ?? 0);
      return index;
    });
  }
  book.commands.commit(
    FormatRangeDelta(
      apply: () =>
          before.forEach((cell, old) => cell.styleIndex = mapped[old]!),
      revert: () => before.forEach((cell, old) => cell.styleIndex = old),
    ),
  );
  book.refresh();
}
