part of 'sample_preservation.dart';

typedef PreviewBar = ({double start, double end, int rgb});
typedef PreviewIcon = ({int level, bool arrows, bool gray});

class IndicatorCell extends SmlCell {
  IndicatorCell(
    SmlCell source,
    this.bar,
    this.icon,
    this.hideValue,
    String? fill,
    String? ink,
    bool? bold,
  ) : super(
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
  final PreviewBar? bar;
  final PreviewIcon? icon;
  final bool hideValue;
}

class _Indicators {
  const _Indicators(
    this.limits,
    this.hide, {
    this.rgb,
    this.min = 10,
    this.max = 90,
    this.kind = '',
    this.reverse = false,
    this.strict = const [],
  });
  final List<_ScaleStop> limits;
  final bool hide, reverse;
  final int? rgb;
  final int min, max;
  final String kind;
  final List<bool> strict;

  static _Indicators? parse(XmlElement rule, String type, List<String> theme) {
    final node = rule.firstChild(type);
    if (node == null) return null;
    final values = node.childrenNamed('cfvo');
    final bars = type == 'dataBar';
    if (values.length != (bars ? 2 : 3)) return null;
    final limits = <_ScaleStop>[];
    for (final value in values) {
      final stop = _threshold(value);
      if (stop == null) return null;
      limits.add(stop);
    }
    bool off(String? value) => value == '0' || value == 'false';
    final hide = off(node.getAttribute('showValue'));
    if (bars) {
      final color = node.firstChild('color');
      if (color == null) return null;
      final rgb = _previewRgb(color, theme);
      final min = int.tryParse(node.getAttribute('minLength') ?? '10');
      final max = int.tryParse(node.getAttribute('maxLength') ?? '90');
      if (rgb == null ||
          min == null ||
          max == null ||
          min < 0 ||
          max > 100 ||
          min > max ||
          max == 0) {
        return null;
      }
      return _Indicators(
        limits,
        hide,
        rgb: int.parse(rgb, radix: 16),
        min: min,
        max: max,
      );
    }
    final kind = node.getAttribute('iconSet') ?? '3TrafficLights1';
    if (!const {
      '3Arrows',
      '3ArrowsGray',
      '3TrafficLights1',
      '3TrafficLights2',
    }.contains(kind)) {
      return null;
    }
    return _Indicators(
      limits,
      hide,
      kind: kind,
      reverse: const {'1', 'true'}.contains(node.getAttribute('reverse')),
      strict: [for (final v in values) off(v.getAttribute('gte'))],
    );
  }

  PreviewIcon? icon(_Distribution data, double n) {
    final mid = limits[1].threshold(data), high = limits[2].threshold(data);
    if (mid > high) return null;
    bool hit(int i, double boundary) =>
        strict[i] ? n > boundary : n >= boundary;
    final level = hit(2, high)
        ? 2
        : hit(1, mid)
        ? 1
        : 0;
    return (
      level: reverse ? 2 - level : level,
      arrows: kind.startsWith('3Arrows'),
      gray: kind.endsWith('Gray'),
    );
  }

  PreviewBar? bar(_Distribution data, double n) {
    final low = limits.first.threshold(data),
        high = limits.last.threshold(data);
    if (low > high) return null;
    // Normalize before subtracting to avoid overflow across opposite extremes.
    final span = low.abs() > high.abs() ? low.abs() : high.abs();
    final mixed = low < 0 && high > 0;
    final negative = high <= 0 && low < 0;
    final axis = mixed
        ? -(low / span) / (high / span - low / span)
        : negative
        ? 1.0
        : 0.0;
    final v = n.clamp(low, high).toDouble();
    final fraction = low == high
        ? 1.0
        : mixed
        ? (v < 0 ? v / low : v / high)
        : negative
        ? (high - v) / (high - low)
        : (v - low) / (high - low);
    final length = mixed && n == 0 ? 0.0 : (min + (max - min) * fraction) / 100;
    final room = negative || (mixed && n < 0) ? -axis : 1 - axis;
    return (start: axis, end: axis + room * length, rgb: rgb!);
  }
}
