import 'dart:math' as math;

/// One anonymous accepted price: how much, and when. Deliberately carries no
/// customer, supplier or order.
class PriceSample {
  final double unitPrice;
  final DateTime createdAt;
  const PriceSample({required this.unitPrice, required this.createdAt});
}

enum PriceVerdict { muchLower, lower, fair, higher }

String _compact(String s) => s.toLowerCase().replaceAll(RegExp(r"[^a-z0-9]"), "");

/// "Brake Pads", "pads, brake" and "brake-pad" all become "brake pad".
String normalizePartName(String name) {
  final words = name
      .toLowerCase()
      .split(RegExp(r"[^a-z0-9]+"))
      .where((w) => w.isNotEmpty)
      .map((w) => w.length > 3 && w.endsWith("s") && !w.endsWith("ss") ? w.substring(0, w.length - 1) : w)
      .toList()
    ..sort();
  return words.join(" ");
}

/// Groups comparable prices, e.g. "toyota|hilux|brake pad". Null when any
/// piece is missing, since the price couldn't be compared meaningfully.
String? priceKeyFor({required String make, required String model, required String partName}) {
  final parts = [_compact(make), _compact(model), normalizePartName(partName)];
  return parts.any((p) => p.isEmpty) ? null : parts.join("|");
}

/// The usual price of one part on one vehicle, from recent accepted prices.
class PriceInsight {
  /// Fewer samples than this is anecdote, not a price range.
  static const minSamples = 3;

  /// Older prices are ignored: exchange-rate swings make them misleading.
  static const maxAge = Duration(days: 180);

  final double low;
  final double high;
  final double median;
  final int count;

  const PriceInsight({required this.low, required this.high, required this.median, required this.count});

  /// Null when there aren't enough recent prices to judge.
  static PriceInsight? fromSamples(List<PriceSample> samples, {DateTime? now}) {
    final cutoff = (now ?? DateTime.now()).subtract(maxAge);
    final prices = samples.where((s) => s.unitPrice > 0 && !s.createdAt.isBefore(cutoff)).map((s) => s.unitPrice).toList()
      ..sort();
    if (prices.length < minSamples) return null;

    final median = _quantile(prices, 0.5);
    // The middle half of prices (so one outlier can't stretch the range), but
    // never tighter than ±10%: near-identical prices shouldn't flag small gaps.
    return PriceInsight(
      low: math.min(_quantile(prices, 0.25), median * 0.9),
      high: math.max(_quantile(prices, 0.75), median * 1.1),
      median: median,
      count: prices.length,
    );
  }

  PriceVerdict verdictFor(double unitPrice) {
    const tolerance = 0.005; // ignores floating-point noise
    if (unitPrice > high + tolerance) return PriceVerdict.higher;
    if (unitPrice >= low - tolerance) return PriceVerdict.fair;
    return unitPrice < median * 0.6 ? PriceVerdict.muchLower : PriceVerdict.lower;
  }

  /// How far above (+) or below (-) the median, as a whole percentage.
  int percentFromMedian(double unitPrice) => ((unitPrice - median) / median * 100).round();

  static double _quantile(List<double> sorted, double q) {
    final position = (sorted.length - 1) * q;
    final lower = position.floor();
    final upper = position.ceil();
    return sorted[lower] + (sorted[upper] - sorted[lower]) * (position - lower);
  }
}
