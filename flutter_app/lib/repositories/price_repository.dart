import '../models/price_insight.dart';
import '../services/price_service.dart';

class PriceRepository {
  final _service = PriceService();

  Future<List<PriceSample>> samplesFor(String partKey) => _service.samplesFor(partKey);
  Future<int> backfill() => _service.backfill();
}
