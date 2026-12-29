part of 'main.dart';

Map<String, dynamic> _position(OfficeController c) => {
  'x': c.viewport.origin.dx,
  'y': c.viewport.origin.dy,
  'scale': c.viewport.scale,
  if (c is SheetEditorController) 'sheet': c.activeSheetIndex,
  if (c is SlideEditorController) 'slide': c.activeSlideIndex,
};

void _restorePosition(OfficeController c, Map<String, dynamic> data) {
  if (c is SheetEditorController && c.workbook.sheets.isNotEmpty) {
    c.setActiveSheet(data['sheet'] ?? 0);
  }
  if (c is SlideEditorController && c.presentation.slides.isNotEmpty) {
    c.setActiveSlide(data['slide'] ?? 0);
  }
  c.viewport.setScale((data['scale'] as num).toDouble());
  c.viewport.origin = Offset(
    (data['x'] as num).toDouble(),
    (data['y'] as num).toDouble(),
  );
}

class DocumentReader extends StatefulWidget {
  const DocumentReader(this.controller, {super.key, required this.onMoved});
  final OfficeController controller;
  final VoidCallback onMoved;

  @override
  State<DocumentReader> createState() => _DocumentReaderState();
}

class _DocumentReaderState extends State<DocumentReader> {
  double startScale = 1;
  Offset anchor = Offset.zero;

  void move(ScaleUpdateDetails gesture) {
    final c = widget.controller;
    final v = c.viewport;
    v.setScale(startScale * gesture.scale);
    v.origin = anchor * v.scale - gesture.localFocalPoint;
    if (c is SheetEditorController) {
      c.clampSheetViewport();
    } else if (c is WordEditorController) {
      // Match Quds WordCanvas page gutters, scrollbar and inter-page gaps.
      final layout = c.documentLaidOut;
      final scale = v.scale * 96 / 72;
      var width = layout.pageSize.width;
      var height = 24.0;
      for (final page in layout.pages) {
        if (page.width > width) width = page.width;
        height += page.height * scale + 24;
      }
      v.clampTo(content: Size(width * scale + 142, height), view: v.extent);
    }
    anchor = (v.origin + gesture.localFocalPoint) / v.scale;
    c.refresh();
    widget.onMoved();
  }

  Widget navigation(
    int index,
    int count,
    void Function(int) select, {
    String? name,
  }) {
    void go(int target) {
      setState(() => select(target));
      widget.onMoved();
    }

    return Row(
      children: [
        IconButton(
          tooltip: context.tr('Previous'),
          onPressed: index > 0 ? () => go(index - 1) : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(
            [?name, '${index + 1} / $count'].join('   '),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        IconButton(
          tooltip: context.tr('Next'),
          onPressed: index + 1 < count ? () => go(index + 1) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    if (c is SlideEditorController) {
      return Column(
        children: [
          Expanded(
            child: InteractiveViewer(
              key: ValueKey(c.activeSlideIndex),
              maxScale: 5,
              child: IgnorePointer(child: QudsSlideEditor(controller: c)),
            ),
          ),
          navigation(
            c.activeSlideIndex,
            c.presentation.slides.length,
            c.setActiveSlide,
          ),
        ],
      );
    }
    return Column(
      children: [
        Expanded(
          child: ClipRect(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: (gesture) {
                startScale = c.viewport.scale;
                anchor =
                    (c.viewport.origin + gesture.localFocalPoint) / startScale;
              },
              onScaleUpdate: move,
              child: IgnorePointer(
                child: switch (c) {
                  WordEditorController w => QudsWordEditor(controller: w),
                  SheetEditorController s => QudsSheetEditor(controller: s),
                  _ => const SizedBox.shrink(),
                },
              ),
            ),
          ),
        ),
        if (c is SheetEditorController && c.workbook.sheets.length > 1)
          navigation(
            c.activeSheetIndex,
            c.workbook.sheets.length,
            c.setActiveSheet,
            name: c.sheet.name,
          ),
      ],
    );
  }
}
