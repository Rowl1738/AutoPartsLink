import 'package:flutter/foundation.dart';
import '../core/utils/app_error.dart';
import '../models/price_insight.dart';
import '../models/procurement_request.dart';
import '../repositories/price_repository.dart';

/// Usual prices for the parts on the request being viewed.
class PriceProvider extends ChangeNotifier {
  final _repository = PriceRepository();

  final Map<String, PriceInsight?> _insights = {};
  String? _error;

  String? get error => _error;

  /// Looks up every part on [request]. A failed lookup just means no
  /// indicator; it must never get in the way of reading quotations.
  Future<void> loadFor(ProcurementRequest request) async {
    final keys = request.items.map((i) => _key(request, i.partName)).whereType<String>().toSet();
    await Future.wait(keys.map((key) async {
      try {
        _insights[key] = PriceInsight.fromSamples(await _repository.samplesFor(key));
      } catch (_) {
        _insights.remove(key);
      }
    }));
    notifyListeners();
  }

  PriceInsight? insightFor(ProcurementRequest request, String partName) => _insights[_key(request, partName)];

  /// True once every lookup for [request] succeeded but none had enough prices.
  bool lacksHistory(ProcurementRequest request) {
    final keys = request.items.map((i) => _key(request, i.partName)).whereType<String>();
    return keys.isNotEmpty && keys.every((k) => _insights.containsKey(k) && _insights[k] == null);
  }

  /// Admin only. Returns the number of prices added, or null on failure.
  Future<int?> backfill() async {
    _error = null;
    try {
      return await _repository.backfill();
    } catch (e) {
      _error = friendlyErrorMessage(e, fallback: "Couldn't update the price history.");
      return null;
    }
  }

  String? _key(ProcurementRequest r, String partName) =>
      priceKeyFor(make: r.vehicleMake, model: r.vehicleModel, partName: partName);
}
