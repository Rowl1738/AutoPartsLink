import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/theme/app_theme.dart';
import '../models/price_insight.dart';

/// How one quoted unit price compares with what customers usually accept.
/// Always icon + words, so the verdict never depends on colour alone.
class FairPriceLabel extends StatelessWidget {
  final PriceInsight insight;
  final double unitPrice;
  const FairPriceLabel({super.key, required this.insight, required this.unitPrice});

  static String _money(double v) => "K${NumberFormat("#,##0.##").format(v)}";

  @override
  Widget build(BuildContext context) {
    final percent = insight.percentFromMedian(unitPrice).abs();
    final (icon, color, verdict) = switch (insight.verdictFor(unitPrice)) {
      PriceVerdict.fair => (Icons.check_circle_outline, AppColors.success, "Fair price"),
      PriceVerdict.lower => (Icons.trending_down, AppColors.primary, "$percent% below usual"),
      PriceVerdict.muchLower => (Icons.warning_amber, AppColors.warning, "$percent% below usual. Check the part is genuine"),
      PriceVerdict.higher => (Icons.trending_up, AppColors.error, "$percent% above usual"),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(verdict, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                Text(
                  "Quoted ${_money(unitPrice)} each · usually ${_money(insight.low)}–${_money(insight.high)} "
                  "(${insight.count} recent orders)",
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
