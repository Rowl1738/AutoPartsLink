import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/constants/firestore_collections.dart';
import '../core/utils/firestore_parsing.dart';
import '../models/price_insight.dart';

/// Anonymous accepted-price history behind the fair-price indicator.
///
/// Each price is two documents sharing a random ID: the public sample in
/// partPrices (no identities), and its source in priceSampleSources, which
/// customers can't read but firestore.rules uses to check the price against
/// the real order.
class PriceService {
  final _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _prices => _db.collection(FirestoreCollections.partPrices);
  CollectionReference<Map<String, dynamic>> get _sources => _db.collection(FirestoreCollections.priceSampleSources);

  Future<List<PriceSample>> samplesFor(String partKey) async {
    final snapshot = await _prices.where("partKey", isEqualTo: partKey).get();
    return snapshot.docs
        .map((d) => PriceSample(unitPrice: toDouble(d.data()["unitPrice"]), createdAt: toDateTime(d.data()["createdAt"])))
        .toList();
  }

  /// Records the prices of a just-placed order. Never throws: the order is
  /// already placed, and an admin can add missed prices with [backfill].
  Future<void> recordOrder({
    required String orderId,
    required String make,
    required String model,
    required List<dynamic> items,
    required List<String> sampleIds,
  }) async {
    for (var i = 0; i < items.length; i++) {
      try {
        final key = _keyFor(make, model, items[i] as Map);
        if (key == null) continue;
        await _write(sampleIds[i], orderId, i, key, items[i]["unitPrice"], FieldValue.serverTimestamp());
      } catch (_) {
        // Best effort, see above.
      }
    }
  }

  /// Admin only: adds prices from past orders that aren't in the history yet.
  /// Safe to run repeatedly. Returns how many prices were added.
  Future<int> backfill() async {
    final results = await Future.wait([
      _db.collection(FirestoreCollections.orders).get(),
      _db.collection(FirestoreCollections.procurementRequests).get(),
      _sources.get(),
    ]);
    final requests = {for (final d in results[1].docs) d.id: d.data()};
    final recorded = {for (final d in results[2].docs) "${d.data()["orderId"]}#${d.data()["itemIndex"]}"};

    var added = 0;
    for (final order in results[0].docs) {
      final data = order.data();
      final request = requests[data["requestId"]];
      final createdAt = data["createdAt"];
      if (request == null || createdAt is! Timestamp) continue;
      final items = data["items"] as List? ?? [];
      final ids = data["priceSampleIds"] as List? ?? [];
      for (var i = 0; i < items.length; i++) {
        if (recorded.contains("${order.id}#$i")) continue;
        final key = _keyFor(request["vehicleMake"] ?? "", request["vehicleModel"] ?? "", items[i] as Map);
        if (key == null) continue;
        final id = i < ids.length ? ids[i] as String : newSampleId();
        await _write(id, order.id, i, key, items[i]["unitPrice"], createdAt);
        added++;
      }
    }
    return added;
  }

  String newSampleId() => _prices.doc().id;

  String? _keyFor(String make, String model, Map<dynamic, dynamic> item) {
    if (item["isAvailable"] == false || toDouble(item["unitPrice"]) <= 0) return null;
    return priceKeyFor(make: make, model: model, partName: item["partName"] ?? "");
  }

  Future<void> _write(String id, String orderId, int itemIndex, String partKey, Object? unitPrice, Object createdAt) {
    final batch = _db.batch();
    batch.set(_sources.doc(id), {"orderId": orderId, "itemIndex": itemIndex});
    batch.set(_prices.doc(id), {"partKey": partKey, "unitPrice": unitPrice, "createdAt": createdAt});
    return batch.commit();
  }
}
