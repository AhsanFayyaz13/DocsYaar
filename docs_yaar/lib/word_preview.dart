part of 'sample_preservation.dart';

// The engine treats floating picture coordinates as page-absolute. Keep the
// layout correction separate from the model used by editing and strict save.
class PreviewWord extends WordEditorController {
  final _anchors = <Object, bool>{};

  Future<int?> loadPreview(Uint8List bytes) async {
    final (working, paper, hints) = await _displayData('docx', bytes);
    _anchors.clear();
    await loadBytesAsync(working);
    if (hints.isEmpty) return paper;
    final pictures = document.sections
        .expand((s) => s.blocks)
        .whereType<WmlVisual>()
        .toList();
    // Unsupported drawings or drawings inside tables may be omitted on import.
    if (pictures.length != hints.length) return paper;
    for (final (index, hint) in hints.indexed) {
      if (hint == null) continue;
      final visual = pictures[index].visual;
      if ((visual.offsetY - hint.offset).abs() < .01 &&
          (visual.width - hint.width).abs() < .01) {
        _anchors[visual] = hint.empty;
      }
    }
    _placePictures();
    return paper;
  }

  @override
  void relayout({bool localEdit = false}) {
    super.relayout(localEdit: localEdit);
    _placePictures();
  }

  void _placePictures() {
    if (_anchors.isEmpty) return;
    final indexes = {for (final (i, p) in document.paragraphs.indexed) p: i};
    final previous = <Object, int>{};
    for (final section in document.sections) {
      int? index;
      for (final block in section.blocks) {
        if (block is WmlVisual &&
            index != null &&
            _anchors.containsKey(block.visual)) {
          previous[block.visual] = index;
        }
        if (block is! WmlVisual) {
          index = block is WmlParagraph ? indexes[block] : null;
        }
      }
    }
    for (final page in documentLaidOut.pages) {
      for (final box in page.frames) {
        final visual = box.visual;
        if (visual == null) continue;
        final index = previous[visual];
        if (index == null) continue;
        final after = _anchors[visual]!;
        // A picture-only paragraph has no line in Quds. Its origin follows
        // the preceding paragraph; a mixed paragraph starts at its first line.
        final lines = page.lines.where((l) => l.paragraphIndex == index);
        if (lines.isEmpty) continue;
        final y = after ? lines.last.y + lines.last.height : lines.first.y;
        box.y = (y + visual.offsetY)
            .clamp(0.0, page.height - box.height)
            .toDouble();
      }
    }
  }
}

typedef _AnchorHint = ({double width, double offset, bool empty});

List<_AnchorHint?> _pictureHints(XmlElement? body) {
  final hints = <_AnchorHint?>[];
  if (body == null) return hints;
  for (final p in body.childrenNamed('p')) {
    final runs = p.childrenNamed('r');
    final empty = !runs.any(
      (r) => r.childrenNamed('t').any((t) => t.text.trim().isNotEmpty),
    );
    for (final r in runs) {
      for (final drawing in r.childrenNamed('drawing')) {
        final anchor = drawing.firstChild('anchor');
        final v = anchor?.firstChild('positionV');
        final offset = int.tryParse(v?.firstChild('posOffset')?.text ?? '');
        final width = int.tryParse(
          anchor?.firstChild('extent')?.getAttribute('cx') ?? '',
        );
        hints.add(
          anchor?.firstChild('wrapNone') != null &&
                  v?.getAttribute('relativeFrom') == 'paragraph' &&
                  offset != null &&
                  width != null
              ? (width: width / 12700, offset: offset / 12700, empty: empty)
              : null,
        );
      }
    }
  }
  return hints;
}
