part of 'sample_preservation.dart';

// Scan populated cells only, even for whole-column references. Share one
// distribution between rules in the same conditionalFormatting group.
class _Distribution {
  const _Distribution(this.sorted, this.mean);
  final List<double> sorted;
  final double mean;

  double percentile(double percent) {
    final index = (sorted.length - 1) * percent / 100;
    final weight = index - index.floor();
    return sorted[index.floor()] * (1 - weight) + sorted[index.ceil()] * weight;
  }

  bool ranked(double value, int rank, bool percent, bool bottom) {
    final n = percent ? (sorted.length * rank / 100).ceil() : rank;
    if (n >= sorted.length) return true;
    return bottom ? value <= sorted[n - 1] : value >= sorted[sorted.length - n];
  }
}

class _ScaleStop {
  const _ScaleStop(this.type, this.value, this.rgb);
  final String type;
  final double value;
  final int rgb;

  double threshold(_Distribution data) {
    final values = data.sorted;
    return switch (type) {
      'min' => values.first,
      'max' => values.last,
      'percent' =>
        values.first * (1 - value / 100) + values.last * (value / 100),
      'percentile' => data.percentile(value),
      _ => value,
    };
  }
}

_ScaleStop? _threshold(XmlElement limit) {
  final type = limit.getAttribute('type') ?? '';
  if (!const {'min', 'max', 'num', 'percent', 'percentile'}.contains(type)) {
    return null;
  }
  final value = type == 'min' || type == 'max'
      ? 0.0
      : double.tryParse(limit.getAttribute('val') ?? '');
  if (value == null || !value.isFinite) return null;
  if (type.startsWith('percent') && (value < 0 || value > 100)) return null;
  return _ScaleStop(type, value, 0);
}

List<_ScaleStop>? _scaleStops(XmlElement rule, List<String> theme) {
  final scale = rule.firstChild('colorScale');
  if (scale == null) return null;
  final limits = scale.childrenNamed('cfvo');
  final colors = scale.childrenNamed('color');
  if (limits.length < 2 ||
      limits.length > 3 ||
      colors.length != limits.length) {
    return null;
  }
  final stops = <_ScaleStop>[];
  for (final (i, limit) in limits.indexed) {
    final stop = _threshold(limit);
    if (stop == null) return null;
    final rgb = _previewRgb(colors[i], theme);
    if (rgb == null) return null;
    stops.add(_ScaleStop(stop.type, stop.value, int.parse(rgb, radix: 16)));
  }
  return stops;
}

String? _scaleFill(List<_ScaleStop> stops, _Distribution data, double n) {
  final low = stops.first.threshold(data);
  final high = stops.last.threshold(data);
  if (low > high) return null;
  var a = stops.first, b = stops.last;
  if (stops.length == 3) {
    final mid = stops[1].threshold(data);
    if (mid < low || mid > high) return null;
    if (n <= mid) {
      b = stops[1];
    } else {
      a = stops[1];
    }
  }
  final start = a.threshold(data), end = b.threshold(data);
  final distance = end - start;
  final t = n <= start
      ? 0.0
      : n >= end
      ? 1.0
      : distance.isFinite
      ? (n - start) / distance
      : (n / 2 - start / 2) / (end / 2 - start / 2);
  if (!t.isFinite) return null;
  var rgb = 0;
  for (final shift in [16, 8, 0]) {
    final left = (a.rgb >> shift) & 255, right = (b.rgb >> shift) & 255;
    rgb |= (left + (right - left) * t).round() << shift;
  }
  return rgb.toRadixString(16).padLeft(6, '0').toUpperCase();
}
