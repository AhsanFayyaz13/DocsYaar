part of 'main.dart';

void finishInput(OfficeController c) {
  if (c is SheetEditorController && c.cellEditor.editing) c.commitCellEdit();
  if (c is SlideEditorController && c.editingText) c.commitTextEdit();
}

const _palette = {
  'Ink': '182C37',
  'Blue': '2456C2',
  'Green': '107353',
  'Red': 'C13932',
  'Gold': 'C98000',
  'Purple': '7C3FBC',
};

class EditorToolbar extends StatelessWidget {
  const EditorToolbar(
    this.c, {
    required this.changed,
    required this.onMoved,
    required this.export,
    super.key,
  });
  final OfficeController c;
  final VoidCallback changed, onMoved, export;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final tools = _Tools(context, changed, onMoved);
      final editor = c;
      return Material(
        elevation: 4,
        color: Theme.of(context).colorScheme.surface,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (editor is SheetEditorController) ...[
              SheetTabs(editor, onMoved: onMoved),
              tools.formulaBar(editor),
            ],
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  tools.button(
                    'Undo',
                    Icons.undo_rounded,
                    c.commands.canUndo ? c.undo : null,
                  ),
                  tools.button(
                    'Redo',
                    Icons.redo_rounded,
                    c.commands.canRedo ? c.redo : null,
                  ),
                  ...switch (editor) {
                    WordEditorController w => tools.word(w),
                    SheetEditorController s => tools.sheet(s),
                    SlideEditorController s => tools.slides(s),
                    _ => <Widget>[],
                  },
                  tools.button('Save a copy', Icons.save_as_outlined, export),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Tools {
  _Tools(this.context, this.changed, this.onMoved);
  final BuildContext context;
  final VoidCallback changed, onMoved;
  Widget button(String label, IconData icon, VoidCallback? action) =>
      IconButton(
        tooltip: context.tr(label),
        onPressed: action,
        icon: Icon(icon),
      );
  Widget menu<T>(
    String label,
    IconData icon,
    Map<String, T> values,
    ValueChanged<T> action,
  ) => PopupMenuButton<T>(
    tooltip: context.tr(label),
    icon: Icon(icon),
    onSelected: action,
    itemBuilder: (_) => [
      for (final e in values.entries)
        PopupMenuItem(
          value: e.value,
          child: Row(
            children: [
              if (identical(values, _palette))
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: CircleAvatar(
                    radius: 8,
                    backgroundColor: Color(
                      int.parse('ff${e.value}', radix: 16),
                    ),
                  ),
                ),
              Flexible(child: Text(context.tr(e.key))),
            ],
          ),
        ),
    ],
  );
  void message(String text) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.tr(text))));
    }
  }

  Future<String?> prompt(
    String label, {
    String value = '',
    String? hint,
    int lines = 1,
  }) {
    var result = value;
    return showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(dialog.tr(label)),
        scrollable: true,
        content: TextFormField(
          initialValue: value,
          autofocus: true,
          maxLines: lines,
          decoration: InputDecoration(hintText: hint),
          onChanged: (text) => result = text,
          onFieldSubmitted: lines == 1 ? (v) => Navigator.pop(dialog, v) : null,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(dialog.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, result),
            child: Text(dialog.tr('Apply')),
          ),
        ],
      ),
    );
  }

  List<Widget> word(WordEditorController w) => [
    button(
      'Bold',
      Icons.format_bold,
      () => w.applyRunFormat((p) => p.bold = !p.bold),
    ),
    button(
      'Italic',
      Icons.format_italic,
      () => w.applyRunFormat((p) => p.italic = !p.italic),
    ),
    button(
      'Underline',
      Icons.format_underline,
      () => w.applyRunFormat(
        (p) => p.underline = p.underline == WmlUnderline.none
            ? WmlUnderline.single
            : WmlUnderline.none,
      ),
    ),
    menu('Font size', Icons.format_size, {
      for (final size in [
        8,
        10,
        11,
        12,
        14,
        16,
        18,
        20,
        24,
        28,
        32,
        36,
        48,
        72,
      ])
        '$size pt': size,
    }, (size) => w.applyRunFormat((p) => p.fontSizeHalfPoints = size * 2)),
    menu(
      'Text colour',
      Icons.format_color_text,
      _palette,
      (color) => w.applyRunFormat((p) => p.color = color),
    ),
    menu(
      'Styles',
      Icons.title,
      {'Normal': 0, 'Heading 1': 1, 'Heading 2': 2, 'Heading 3': 3},
      (i) {
        if (i == 0) {
          w.applyStyle('Normal');
        } else {
          w.applyHeading(i);
        }
        changed();
      },
    ),
    button(
      'Bullets',
      Icons.format_list_bulleted,
      () => w.toggleList(numbered: false),
    ),
    button(
      'Numbering',
      Icons.format_list_numbered,
      () => w.toggleList(numbered: true),
    ),
    menu('Alignment', Icons.format_align_left, {
      'Left': WmlJustification.left,
      'Centre': WmlJustification.center,
      'Right': WmlJustification.right,
      'Justify': WmlJustification.justify,
    }, (v) => w.applyParagraphFormat((p) => p.justification = v)),
    button(
      'Right to left',
      Icons.format_textdirection_r_to_l,
      () => w.setParagraphDirection(rtl: true),
    ),
    button(
      'Left to right',
      Icons.format_textdirection_l_to_r,
      () => w.setParagraphDirection(rtl: false),
    ),
    menu(
      'Insert table',
      Icons.table_chart_outlined,
      {'2 × 2': 2, '3 × 3': 3, '4 × 4': 4},
      (n) {
        w.insertTable(rows: n, columns: n);
        changed();
      },
    ),
    button('Insert picture', Icons.add_photo_alternate_outlined, () async {
      try {
        final data = await _storage.invokeMapMethod<String, dynamic>('picture');
        if (data == null || !context.mounted) return;
        final width = (data['width'] as int).toDouble();
        final height = (data['height'] as int).toDouble();
        final factor = (width / 300).clamp(1.0, double.infinity);
        final scale = (height / 400).clamp(factor, double.infinity);
        w.insertPicture(
          OfficeVisual(
            kind: OfficeVisualKind.picture,
            title: 'Picture',
            imageBytes: data['bytes'],
            width: width / scale,
            height: height / scale,
          ),
        );
        changed();
      } on PlatformException catch (e) {
        message(e.message ?? 'Image unavailable');
      }
    }),
    button('Find', Icons.search, () async {
      final text = await prompt(
        'Find',
        value: w.findSession.options?.query ?? '',
      );
      if (text == null || text.isEmpty || !context.mounted) return;
      if (w.find(OfficeFindOptions(query: text)).isEmpty) message('No matches');
    }),
    button(
      'Next match',
      Icons.arrow_downward,
      w.findSession.hits.isEmpty ? null : () => w.findNext(),
    ),
    button('Replace all', Icons.find_replace, () async {
      final q = await prompt('Find', value: w.findSession.options?.query ?? '');
      if (q == null || q.isEmpty || !context.mounted) return;
      final v = await prompt('Replace all');
      if (v == null || !context.mounted) return;
      final count = w.replaceAll(OfficeFindOptions(query: q, replaceWith: v));
      if (count > 0) changed();
      message('${context.tr("Replacements")} · $count');
    }),
    button('Select word', Icons.select_all, w.selectWordAtCaret),
    button('Select paragraph', Icons.notes, w.selectParagraphAtCaret),
  ];

  List<Widget> slides(SlideEditorController s) {
    final i = s.activeSlideIndex;
    final slides = s.presentation.slides;
    final shape = s.selected;
    void go(int n) {
      finishInput(s);
      s.setActiveSlide(n);
      onMoved();
    }

    return [
      button('Previous', Icons.chevron_left, i > 0 ? () => go(i - 1) : null),
      Text('${i + 1} / ${slides.length}'),
      button(
        'Next',
        Icons.chevron_right,
        i + 1 < slides.length ? () => go(i + 1) : null,
      ),
      button('Present', Icons.slideshow, () {
        finishInput(s);
        s.startShow(from: i);
        if (!s.isPresenting) return;
        // Quds inserts its own fullscreen stage. Place controls above it.
        final controls = OverlayEntry(
          builder: (ctx) => Positioned(
            bottom: 8,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Center(
                child: Material(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(28),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        color: Colors.white,
                        tooltip: ctx.tr('Previous'),
                        onPressed: s.showPrevious,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      IconButton(
                        color: Colors.white,
                        tooltip: ctx.tr('End show'),
                        onPressed: s.endShow,
                        icon: const Icon(Icons.stop_circle_outlined),
                      ),
                      IconButton(
                        color: Colors.white,
                        tooltip: ctx.tr('Next'),
                        onPressed: s.showNext,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        Overlay.of(context, rootOverlay: true).insert(controls);
        void cleanup() {
          if (s.isPresenting) return;
          s.removeListener(cleanup);
          controls.remove();
          controls.dispose();
        }

        s.addListener(cleanup);
      }),
      menu('Choose shape', Icons.category_outlined, {
        for (final (n, item) in s.slide.shapes.indexed)
          '${n + 1} · ${item.name}': item,
      }, (item) => s.selectShape(item)),
      button(
        'Edit text',
        Icons.edit_outlined,
        shape == null
            ? null
            : () async {
                finishInput(s);
                final value = await prompt(
                  'Edit text',
                  value: shape.text,
                  lines: 4,
                );
                if (context.mounted && value != null) {
                  s.updateSelected(text: value);
                }
              },
      ),
      if (shape != null) ...[
        menu(
          'Fill colour',
          Icons.format_color_fill,
          _palette,
          (v) => s.updateSelected(fillColor: v),
        ),
        menu('Move shape', Icons.open_with, {
          'Left': (-1, 0),
          'Right': (1, 0),
          'Up': (0, -1),
          'Down': (0, 1),
        }, (d) => s.nudgeSelected(d.$1 * 63500, d.$2 * 63500)),
        menu('Font size', Icons.format_size, {
          for (final n in [12, 16, 20, 24, 32, 40, 48, 60])
            '$n pt': n.toDouble(),
        }, (n) => s.updateSelected(fontSizePt: n)),
      ],
      button('Add slide', Icons.add_box_outlined, () {
        s.insertClonedSlide(
          PmlSlide(
            id: 1,
            shapes: [
              PmlShape(
                id: 2,
                name: 'Title',
                text: context.tr('New slide'),
                transform: const PmlTransform(
                  x: 700000,
                  y: 700000,
                  cx: 7400000,
                  cy: 1000000,
                ),
              ),
            ],
          ),
          afterIndex: i,
        );
        onMoved();
      }),
      button('Duplicate slide', Icons.copy_all, () {
        duplicateWithLayout(s, i);
        onMoved();
      }),
      button(
        'Move earlier',
        Icons.move_up,
        i > 0
            ? () {
                s.reorderSlide(i, i - 1);
                onMoved();
              }
            : null,
      ),
      button(
        'Move later',
        Icons.move_down,
        i + 1 < slides.length
            ? () {
                s.reorderSlide(i, i + 1);
                onMoved();
              }
            : null,
      ),
      button('Speaker notes', Icons.speaker_notes_outlined, () async {
        final slide = s.slide;
        final old = slide.notes;
        final text = await prompt('Speaker notes', value: old, lines: 5);
        if (!context.mounted || text == null || text == old) return;
        s.commands.commit(
          FormatRangeDelta(
            apply: () => slide.notes = text,
            revert: () => slide.notes = old,
          ),
        );
        s.refresh();
      }),
    ];
  }
}
