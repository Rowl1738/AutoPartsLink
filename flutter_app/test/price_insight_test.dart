import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:autopartslink/models/price_insight.dart';
import 'package:autopartslink/widgets/fair_price_label.dart';

void main() {
  final now = DateTime(2026, 11, 24);
  List<PriceSample> samples(List<double> prices, {int daysAgo = 10}) =>
      [for (final p in prices) PriceSample(unitPrice: p, createdAt: now.subtract(Duration(days: daysAgo)))];

  group("matching", () {
    test("different spellings of a part match", () {
      for (final name in ["Brake Pads", "brake pad", "Pads, Brake", "BRAKE-PADS "]) {
        expect(normalizePartName(name), "brake pad", reason: name);
      }
      expect(normalizePartName("Glass"), "glass");
    });

    test("keys keep vehicles and parts apart", () {
      String? key(String make, String model, String part) => priceKeyFor(make: make, model: model, partName: part);
      expect(key("Toyota", "Hi-Lux", "Brake pads"), key("toyota", "hilux", "brake pad"));
      expect(key("Toyota", "Hilux", "Brake pads"), isNot(key("Toyota", "Corolla", "Brake pads")));
      expect(key("Toyota", "Hilux", "Brake pads"), isNot(key("Toyota", "Hilux", "Brake discs")));
      expect(key("Toyota", "", "Brake pads"), isNull);
      expect(key("Toyota", "Hilux", "---"), isNull);
    });
  });

  group("usual price", () {
    test("needs three recent prices", () {
      expect(PriceInsight.fromSamples([], now: now), isNull);
      expect(PriceInsight.fromSamples(samples([40, 45]), now: now), isNull);
      expect(PriceInsight.fromSamples(samples([40, 45, 50]), now: now)!.count, 3);
    });

    test("ignores old and invalid prices", () {
      final mixed = [...samples([40, 45]), ...samples([10], daysAgo: 181), ...samples([0])];
      expect(PriceInsight.fromSamples(mixed, now: now), isNull);
    });

    test("is the middle half of prices, whatever their order", () {
      final i = PriceInsight.fromSamples(samples([60, 20, 40, 30, 50]), now: now)!;
      expect([i.low, i.median, i.high], [30, 40, 50]);
    });

    test("one extreme price doesn't stretch the range", () {
      final i = PriceInsight.fromSamples(samples([40, 42, 44, 46, 9000]), now: now)!;
      expect(i.high, lessThan(50));
    });

    test("identical prices still allow 10% either way", () {
      final i = PriceInsight.fromSamples(samples([100, 100, 100]), now: now)!;
      expect(i.low, closeTo(90, 0.001));
      expect(i.high, closeTo(110, 0.001));
    });
  });

  test("verdicts, including the edges of the range", () {
    const i = PriceInsight(low: 90, high: 110, median: 100, count: 5);
    expect(i.verdictFor(110.01), PriceVerdict.higher);
    expect(i.verdictFor(110), PriceVerdict.fair);
    expect(i.verdictFor(90), PriceVerdict.fair);
    expect(i.verdictFor(89), PriceVerdict.lower);
    expect(i.verdictFor(60), PriceVerdict.lower);
    expect(i.verdictFor(59), PriceVerdict.muchLower);
    expect(i.percentFromMedian(125), 25);
    expect(i.percentFromMedian(50), -50);
  });

  testWidgets("label shows each verdict and fits a narrow screen", (tester) async {
    tester.view.physicalSize = const Size(260, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const i = PriceInsight(low: 900000, high: 1100000, median: 1000000, count: 12);
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Column(children: [
          FairPriceLabel(insight: i, unitPrice: 1000000),
          FairPriceLabel(insight: i, unitPrice: 1250000),
          FairPriceLabel(insight: i, unitPrice: 800000),
          FairPriceLabel(insight: i, unitPrice: 400000),
        ]),
      ),
    ));
    expect(find.text("Fair price"), findsOneWidget);
    expect(find.text("25% above usual"), findsOneWidget);
    expect(find.text("20% below usual"), findsOneWidget);
    expect(find.text("60% below usual. Check the part is genuine"), findsOneWidget);
    expect(find.textContaining("usually K900,000–K1,100,000 (12 recent orders)"), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });
}
