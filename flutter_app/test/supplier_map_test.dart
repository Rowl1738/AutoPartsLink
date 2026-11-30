import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:autopartslink/core/utils/geo.dart';
import 'package:autopartslink/models/supplier_listing.dart';
import 'package:autopartslink/widgets/supplier_map.dart';

SupplierListing _supplier(String name, [double? lat, double? lng]) =>
    SupplierListing(id: name, username: name, latitude: lat, longitude: lng);

void main() {
  const blantyre = LatLng(-15.786, 35.0058);

  final limbe = _supplier("Limbe Spares", -15.81, 35.05);
  final lilongwe = _supplier("Lilongwe Parts", -13.9626, 33.7741);
  final noPin = _supplier("No Pin Motors");

  test("only usable coordinates become map points", () {
    expect(latLngOrNull(-15.8, 35), isNotNull);
    expect(latLngOrNull(null, 35), isNull);
    expect(latLngOrNull(0, 0), isNull);
    expect(latLngOrNull(95, 35), isNull);
    expect(latLngOrNull(double.nan, 35), isNull);
  });

  test("distance is in kilometres and reads well", () {
    expect(distanceKm(blantyre, lilongwe.location!), closeTo(242, 5));
    expect(formatDistance(0.32), "300 m away");
    expect(formatDistance(4.26), "4.3 km away");
    expect(formatDistance(241.7), "242 km away");
  });

  test("nearest suppliers come first, unplaced ones last", () {
    final all = [noPin, lilongwe, limbe];
    expect(sortByDistance(all, blantyre), [limbe, lilongwe, noPin]);
    expect(sortByDistance(all, null), all);
  });

  Future<void> pump(WidgetTester tester, List<SupplierListing> suppliers, {LatLng? me}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SupplierMap(suppliers: suppliers, myLocation: me, cardBuilder: (s) => Text("card:${s.displayName}"))),
    ));
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets("tapping a pin shows that supplier", (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, [limbe, lilongwe, noPin], me: blantyre);
    expect(find.textContaining("card:"), findsNothing);
    expect(find.textContaining("1 supplier isn't on the map yet"), findsOneWidget);

    await tester.tap(find.bySemanticsLabel("Lilongwe Parts"));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text("card:Lilongwe Parts"), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets("a single supplier and no placed suppliers both render", (tester) async {
    await pump(tester, [limbe]);
    expect(tester.takeException(), isNull);
    await pump(tester, [noPin]);
    expect(find.textContaining("None of these suppliers"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
