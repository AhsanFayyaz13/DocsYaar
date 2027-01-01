part of 'main.dart';

// Match Quds 1.6.1 grid headers and frozen panes. Only visit visible cells.
class SheetIndicators extends CustomPainter {
  SheetIndicators(this.book) : super(repaint: book);
  final PreviewBook book;

  @override
  void paint(Canvas canvas, Size size) {
    if (!book.hasIndicators) return;
    final s = book.sheet;
    final scale = book.viewport.scale;
    final offset = book.viewport.origin;
    final head = book.config.showGridHeaders ? 28.0 : 0.0;
    final top =
        (book.config.showGridHeaders ? 20.0 : 0.0) +
        (book.config.showFormulaBar ? 28.0 : 0.0);
    final width = size.width - head, height = size.height - top;
    if (width <= 0 || height <= 0 || scale <= 0) return;
    canvas.save();
    canvas.translate(s.rightToLeft ? size.width - head : head, top);
    if (s.rightToLeft) canvas.scale(-1, 1);
    canvas.clipRect(Rect.fromLTWH(0, 0, width, height));
    final cols = _axis(
      s.freezeCols,
      width,
      offset.dx,
      scale,
      s.columnAt,
      s.columnLeft,
      SmlWorksheet.excelColumnCount,
      82,
    );
    final rows = _axis(
      s.freezeRows,
      height,
      offset.dy,
      scale,
      s.rowAt,
      s.rowTop,
      SmlWorksheet.excelRowCount,
      256,
    );
    for (final row in rows) {
      for (final col in cols) {
        final cell = s.cellOrNull(SmlCellRef(col.index, row.index));
        if (cell is! IndicatorCell || (cell.bar == null && cell.icon == null)) {
          continue;
        }
        final rect = Rect.fromLTRB(
          col.start,
          row.start,
          col.end,
          row.end,
        ).deflate(1);
        if (rect.isEmpty) continue;
        canvas.save();
        canvas.clipRect(
          Rect.fromLTRB(col.clip, row.clip, width, height).intersect(rect),
        );
        if (cell.bar case final bar?) {
          final start = rect.left + rect.width * bar.start;
          final end = rect.left + rect.width * bar.end;
          final color = Color(0xff000000 | bar.rgb);
          final area = Rect.fromLTRB(
            math.min(start, end),
            rect.top,
            math.max(start, end),
            rect.bottom,
          );
          canvas.drawRect(
            area,
            Paint()..color = cell.hideValue ? color : color.withAlpha(55),
          );
          canvas.drawRect(
            Rect.fromLTRB(area.left, area.bottom - 2, area.right, area.bottom),
            Paint()..color = color,
          );
          if (bar.start > 0 && bar.start < 1) {
            canvas.drawLine(
              Offset(start, rect.top),
              Offset(start, rect.bottom),
              Paint()..color = const Color(0x88606060),
            );
          }
        }
        if (cell.icon case final icon?) {
          final left = s.rightToLeft
              ? cell.horizontalAlign == SmlHAlign.left
              : cell.horizontalAlign == SmlHAlign.right;
          final radius = math.min(
            6.0 * scale,
            math.min(rect.height * .38, rect.width * .18),
          );
          final x = cell.hideValue
              ? rect.center.dx
              : left
              ? rect.left + radius + 2
              : rect.right - radius - 2;
          canvas.translate(x, rect.center.dy);
          if (s.rightToLeft) canvas.scale(-1, 1);
          final paint = Paint()
            ..color = icon.gray
                ? const Color(0xff555555)
                : const [
                    Color(0xffc83232),
                    Color(0xffe39b05),
                    Color(0xff16834b),
                  ][icon.level];
          if (icon.arrows) {
            canvas.rotate((1 - icon.level) * math.pi / 2);
            canvas.scale(radius);
            canvas.drawPath(
              Path()
                ..moveTo(-1, -.29)
                ..lineTo(0, -.29)
                ..lineTo(0, -.85)
                ..lineTo(1, 0)
                ..lineTo(0, .85)
                ..lineTo(0, .29)
                ..lineTo(-1, .29)
                ..close(),
              paint,
            );
          } else {
            canvas.drawCircle(Offset.zero, radius, paint);
            canvas.drawCircle(
              Offset.zero,
              radius,
              Paint()
                ..style = PaintingStyle.stroke
                ..color = const Color(0x66000000),
            );
          }
        }
        canvas.restore();
      }
    }
    canvas.restore();
  }

  List<({int index, double start, double end, double clip})> _axis(
    int frozen,
    double extent,
    double scroll,
    double scale,
    int Function(double) at,
    double Function(int) position,
    int count,
    int limit,
  ) {
    final items = <({int index, double start, double end, double clip})>[];
    final split = frozen.clamp(0, count);
    final boundary = position(split) * scale;
    void span(int first, int stop, double shift, double clip) {
      for (var i = first; i < stop && i - first < limit; i++) {
        final a = position(i) * scale - shift;
        if (a >= extent) break;
        final b = position(i + 1) * scale - shift;
        if (b > clip && b > a) {
          items.add((index: i, start: a, end: b, clip: clip));
        }
      }
    }

    span(0, split, 0, 0);
    if (boundary < extent && split < count) {
      span(
        at((scroll + boundary) / scale).clamp(split, count - 1),
        count,
        scroll,
        boundary,
      );
    }
    return items;
  }

  @override
  bool shouldRepaint(SheetIndicators oldDelegate) => oldDelegate.book != book;
}
