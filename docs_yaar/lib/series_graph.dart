part of 'main.dart';

// A single series, with the same cached/live values as the accessible list.
class _SeriesGraph extends StatefulWidget {
  const _SeriesGraph(this.kind, this.points, {super.key});
  final String kind;
  final List<(String, num)> points;

  @override
  State<_SeriesGraph> createState() => _SeriesGraphState();
}

class _SeriesGraphState extends State<_SeriesGraph> {
  int selected = 0;

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final index = selected.clamp(0, points.length - 1);
    final (label, value) = points[index];
    final colors = Theme.of(context).colorScheme;
    final painter = _SeriesPainter(widget.kind, points, index, colors);
    final share = painter.radial && painter.total > 0
        ? '  ·  ${(100 * painter.values[index] / painter.total).toStringAsFixed(1)}%'
        : '';
    void select(Offset position, Size size) {
      final next = painter.indexAt(position, size);
      if (next != null && next != selected) setState(() => selected = next);
    }

    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: LayoutBuilder(
              builder: (_, box) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (tap) => select(tap.localPosition, box.biggest),
                onHorizontalDragUpdate: (drag) =>
                    select(drag.localPosition, box.biggest),
                child: CustomPaint(
                  key: const ValueKey('series-plot'),
                  painter: painter,
                  size: box.biggest,
                ),
              ),
            ),
          ),
        ),
        Row(
          children: [
            IconButton(
              tooltip: context.tr('Previous'),
              icon: const Icon(Icons.chevron_left),
              onPressed: index == 0
                  ? null
                  : () => setState(() => selected = index - 1),
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  '${index + 1} / ${points.length}   ·   $label   ·   $value$share',
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            IconButton(
              tooltip: context.tr('Next'),
              icon: const Icon(Icons.chevron_right),
              onPressed: index + 1 >= points.length
                  ? null
                  : () => setState(() => selected = index + 1),
            ),
          ],
        ),
      ],
    );
  }
}

class _SeriesPainter extends CustomPainter {
  _SeriesPainter(this.kind, this.points, this.selected, this.colors);
  final String kind;
  final List<(String, num)> points;
  final int selected;
  final ColorScheme colors;
  bool get radial => kind == 'pieChart' || kind == 'doughnutChart';
  late final double scale = points.fold<double>(
    0,
    (peak, p) => math.max(peak, p.$2.abs().toDouble()),
  );
  late final values = [for (final p in points) scale == 0 ? 0.0 : p.$2 / scale];
  late final total = values.fold<double>(0, (a, b) => a + b);

  int? indexAt(Offset tap, Size size) {
    if (!radial) {
      return (tap.dx / size.width * points.length).floor().clamp(
        0,
        points.length - 1,
      );
    }
    final delta = tap - size.center(Offset.zero);
    if (delta.distance > size.shortestSide / 2) return null;
    if (kind == 'doughnutChart' && delta.distance < size.shortestSide / 4) {
      return null;
    }
    var remaining =
        ((delta.direction + math.pi / 2) % (2 * math.pi)) /
        (2 * math.pi) *
        total;
    for (final (i, v) in values.indexed) {
      remaining -= v;
      if (remaining < 0) return i;
    }
    return null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final brush = Paint()..color = colors.primary;
    if (radial) {
      final center = size.center(Offset.zero);
      final radius = size.shortestSide / 2;
      var angle = -math.pi / 2;
      for (final (i, v) in values.indexed) {
        final sweep = v / total * math.pi * 2;
        brush.color = HSLColor.fromAHSL(
          1,
          (166 + i * 137.5) % 360,
          .6,
          i == selected ? .37 : .68,
        ).toColor();
        canvas.drawArc(
          Rect.fromCircle(
            center: center,
            radius: radius * (i == selected ? 1 : .93),
          ),
          angle,
          sweep,
          true,
          brush,
        );
        angle += sweep;
      }
      if (kind == 'doughnutChart') {
        canvas.drawCircle(center, radius * .5, brush..color = colors.surface);
      }
      return;
    }
    final low = math.min(0.0, values.reduce(math.min));
    final high = math.max(0.0, values.reduce(math.max));
    final step = size.width / points.length;
    double y(double value) =>
        (high - value) / (high == low ? 1 : high - low) * size.height;
    final baseline = y(0);
    canvas.drawLine(
      Offset(0, baseline),
      Offset(size.width, baseline),
      brush..color = colors.outline,
    );
    Offset? previous;
    for (final (i, v) in values.indexed) {
      final point = Offset((i + .5) * step, y(v));
      final active = selected == i;
      final color = v < 0 ? colors.error : colors.primary;
      if (kind == 'lineChart') {
        if (previous != null) {
          canvas.drawLine(
            previous,
            point,
            brush
              ..color = colors.primary
              ..strokeWidth = 2,
          );
        }
        if (!active && step > 8) {
          canvas.drawCircle(point, 3, brush..color = color);
        }
      } else {
        brush.color = active ? color : color.withValues(alpha: .45);
        canvas.drawRect(
          Rect.fromPoints(
            Offset(point.dx - step * .34, baseline),
            point.translate(step * .34, 0),
          ),
          brush,
        );
      }
      previous = point;
    }
    final marker = Offset((selected + .5) * step, y(values[selected]));
    canvas.drawCircle(marker, 7, brush..color = colors.surface);
    canvas.drawCircle(marker, 5, brush..color = colors.onSurface);
  }

  @override
  bool shouldRepaint(_SeriesPainter old) =>
      old.selected != selected ||
      old.kind != kind ||
      old.colors != colors ||
      !listEquals(old.points, points);
}
