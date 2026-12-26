import 'dart:math' as math;

/// A round step for a chart's value axis, so about [ticks] labels fit:
/// 1, 2, 2.5 or 5 times a power of ten (27,000 kg gives 10,000, so labels
/// read 0, 10k, 20k, 30k instead of a crowded 1k, 2k ... 27k). Pure, so
/// tested.
double niceAxisStep(double max, {int ticks = 4}) {
  if (max <= 0) return 1;
  final raw = max / ticks;
  final power = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  for (final m in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
    if (raw <= m * power) return m * power;
  }
  return 10 * power;
}

/// The top of the axis: the first step at or above [max] (plus a little
/// headroom), so the tallest bar never touches the top label.
double niceAxisMax(double max, {int ticks = 4}) {
  final step = niceAxisStep(max * 1.05, ticks: ticks);
  return math.max(step, (max * 1.05 / step).ceil() * step);
}
