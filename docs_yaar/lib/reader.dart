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

Future<int?> _pickPage(
  BuildContext context,
  int count, {
  bool slides = false,
}) async {
  String digits = '';
  final form = GlobalKey<FormState>();
  return showDialog<int>(
    context: context,
    builder: (dialog) {
      void submit() {
        if (form.currentState!.validate()) {
          Navigator.pop(dialog, int.parse(digits) - 1);
        }
      }

      return AlertDialog(
        scrollable: true,
        title: Text(context.tr(slides ? 'Go to slide' : 'Go to page')),
        content: Form(
          key: form,
          child: TextFormField(
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.go,
            decoration: InputDecoration(
              labelText:
                  '${context.tr(slides ? 'Slide number' : 'Page number')} (1–$count)',
            ),
            onChanged: (value) {
              digits = value.trim().replaceAllMapped(
                RegExp('[٠-٩۰-۹]'),
                (m) => (m[0]!.codeUnitAt(0) & 15).toString(),
              );
            },
            validator: (_) {
              final n = int.tryParse(digits, radix: 10);
              if (n == null || n < 1 || n > count) {
                return '${context.tr(slides ? 'Enter a slide from' : 'Enter a page from')} 1–$count';
              }
              return null;
            },
            onFieldSubmitted: (_) => submit(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(onPressed: submit, child: Text(context.tr('Go'))),
        ],
      );
    },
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
  int? selectedPage;

  void move(ScaleUpdateDetails gesture) {
    final c = widget.controller;
    final v = c.viewport;
    v.setScale(startScale * gesture.scale);
    v.origin = anchor * v.scale - gesture.localFocalPoint;
    if (c is SheetEditorController) {
      c.clampSheetViewport();
    } else if (c is WordEditorController) {
      selectedPage = null;
      clampWord(c);
    }
    anchor = (v.origin + gesture.localFocalPoint) / v.scale;
    c.refresh();
    widget.onMoved();
  }

  void clampWord(WordEditorController c) {
    // Match Quds WordCanvas page gutters, scrollbar and inter-page gaps.
    final v = c.viewport;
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

  Widget wordNavigation(WordEditorController c) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final layout = c.documentLaidOut;
      final v = c.viewport;
      final scale = v.scale * 96 / 72;
      // At low zoom the last pages can share the same clamped scroll offset.
      final index =
          selectedPage ?? layout.pageIndexAtContentY(v.origin.dy + 24, scale);
      return navigation(index, layout.pages.length, (target) {
        selectedPage = target;
        v.origin = Offset(v.origin.dx, layout.pageStackTop(target, scale) - 24);
        clampWord(c);
        c.refresh();
      });
    },
  );

  Widget navigation(
    int index,
    int count,
    void Function(int) select, {
    bool slides = false,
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
          child: Tooltip(
            message: context.tr(slides ? 'Go to slide' : 'Go to page'),
            child: TextButton(
              onPressed: () async {
                final target = await _pickPage(context, count, slides: slides);
                if (mounted && target != null) go(target);
              },
              child: Text('${index + 1} / $count'),
            ),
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
            slides: true,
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
                  PreviewBook s => CustomPaint(
                    foregroundPainter: SheetIndicators(s),
                    child: QudsSheetEditor(controller: s),
                  ),
                  SheetEditorController s => QudsSheetEditor(controller: s),
                  _ => const SizedBox.shrink(),
                },
              ),
            ),
          ),
        ),
        if (c is WordEditorController && c.documentLaidOut.pages.length > 1)
          wordNavigation(c),
        if (c is SheetEditorController) SheetTabs(c, onMoved: widget.onMoved),
      ],
    );
  }
}
