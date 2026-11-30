import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:autopartslink/core/utils/app_error.dart';
import 'package:autopartslink/models/order.dart';
import 'package:autopartslink/models/payment.dart';
import 'package:autopartslink/models/platform_stats.dart';
import 'package:autopartslink/models/quotation.dart';
import 'package:autopartslink/providers/auth_provider.dart';
import 'package:autopartslink/providers/order_provider.dart';
import 'package:autopartslink/screens/customer/checkout_screen.dart';
import 'package:autopartslink/services/payment_service.dart';

void main() {
  final gateway = PaymentService(latency: Duration.zero, random: Random(1));

  group("validation", () {
    test("mobile numbers follow the network prefix", () {
      expect(PaymentService.mobileError(PaymentMethod.airtelMoney, "0991 234 567"), isNull);
      expect(PaymentService.mobileError(PaymentMethod.airtelMoney, "+265 991 234 567"), isNull);
      expect(PaymentService.mobileError(PaymentMethod.airtelMoney, "0881234567"), contains("09"));
      expect(PaymentService.mobileError(PaymentMethod.tnmMpamba, "0881234567"), isNull);
      expect(PaymentService.mobileError(PaymentMethod.tnmMpamba, "08812"), isNotNull);
    });

    test("card number, expiry and CVV", () {
      expect(PaymentService.cardNumberError("4242 4242 4242 4242"), isNull);
      expect(PaymentService.cardNumberError("4242 4242 4242 4241"), isNotNull); // fails Luhn
      final now = DateTime(2026, 11, 22);
      expect(PaymentService.expiryError("11/26", now: now), isNull); // valid through end of month
      expect(PaymentService.expiryError("10/26", now: now), "This card has expired");
      expect(PaymentService.expiryError("13/30", now: now), "Invalid month");
      expect(PaymentService.cvvError("12"), isNotNull);
      expect(PaymentService.cvvError("123"), isNull);
      expect(PaymentService.cardBrand("5555555555554444"), "Mastercard");
    });
  });

  group("simulated charge", () {
    test("mobile money is PAID with a reference and a masked number", () async {
      final p = await gateway.charge(const PaymentDetails(method: PaymentMethod.airtelMoney, phone: "0991234567"), amount: 250);
      expect(p.status, PaymentStatus.paid);
      expect(p.amount, 250);
      expect(p.reference, startsWith("TXN-"));
      expect(p.account, "099•••4567");
    });

    test("card stores only the last four digits", () async {
      final p = await gateway.charge(
        const PaymentDetails(method: PaymentMethod.card, cardNumber: "4242 4242 4242 4242", cardExpiry: "12/30", cardCvv: "123", cardName: "A Banda"),
        amount: 99.5,
      );
      expect(p.account, "•••• 4242 (Visa)");
      expect(p.toMap().values.join(), isNot(contains("424242")));
      expect(p.toMap().containsKey("cvv"), isFalse);
    });

    test("cash on delivery is PENDING and not charged", () async {
      final p = await gateway.charge(const PaymentDetails(method: PaymentMethod.cashOnDelivery), amount: 10);
      expect(p.status, PaymentStatus.pending);
      expect(p.reference, isEmpty);
    });

    test("test cards and numbers fail", () async {
      await expectLater(
        gateway.charge(
          const PaymentDetails(method: PaymentMethod.card, cardNumber: PaymentService.declinedCard, cardExpiry: "12/30", cardCvv: "123", cardName: "A"),
          amount: 10,
        ),
        throwsA(isA<AppException>().having((e) => e.message, "message", contains("declined"))),
      );
      await expectLater(
        gateway.charge(const PaymentDetails(method: PaymentMethod.tnmMpamba, phone: "0881230000"), amount: 10),
        throwsA(isA<AppException>().having((e) => e.message, "message", contains("insufficient funds"))),
      );
    });
  });

  test("Payment round-trips through its Firestore map", () {
    final p = Payment.fromMap({
      ...const Payment(method: PaymentMethod.tnmMpamba, status: PaymentStatus.refunded, amount: 12, reference: "TXN-1", account: "088•••1234").toMap(),
      "refundedAt": DateTime(2026, 11, 1),
    });
    expect(p.method, PaymentMethod.tnmMpamba);
    expect(p.status, PaymentStatus.refunded);
    expect(p.refundedAt, DateTime(2026, 11, 1));
    expect(paymentStatusLabel(PaymentStatus.pending, PaymentMethod.cashOnDelivery), "Pay on delivery");
  });

  test("PlatformStats totals collected and outstanding payments", () {
    Order order(OrderStatus status, Payment? payment) => Order(
          id: "o${status.index}${payment?.status.index}",
          quotationId: "q", requestId: "r", customerId: "c", customerName: "C", supplierId: "s", supplierName: "S",
          status: status, fulfilmentMethod: FulfilmentMethod.delivery, payment: payment, createdAt: DateTime(2026, 11, 1),
          items: [OrderItem(requestItemId: "i", partName: "P", quantity: 1, unitPrice: payment?.amount ?? 5)],
        );
    final s = PlatformStats.compute(now: DateTime(2026, 11, 22), users: [], requests: [], quotations: [], orders: [
      order(OrderStatus.completed, const Payment(method: PaymentMethod.card, status: PaymentStatus.paid, amount: 100)),
      order(OrderStatus.processing, const Payment(method: PaymentMethod.cashOnDelivery, status: PaymentStatus.pending, amount: 40)),
      order(OrderStatus.cancelled, const Payment(method: PaymentMethod.airtelMoney, status: PaymentStatus.refunded, amount: 70)),
      order(OrderStatus.processing, null), // pre-payments order
    ]);
    expect(s.collected, 100);
    expect(s.cashOutstanding, 40);
    expect(s.paymentsByMethod.map((e) => e.value), [1, 0, 1, 1]);
  });

  testWidgets("Checkout switches payment fields and validates", (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final quotation = Quotation(
      id: "q1", requestId: "r1", customerId: "c1", supplierId: "s1", supplierName: "Blantyre Spares", status: QuotationStatus.submitted,
      items: [QuotationItem(requestItemId: "i1", partName: "Brake pads", unitPrice: 45, quantity: 2)],
      createdAt: DateTime(2026, 11, 1),
    );
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth()),
        ChangeNotifierProvider<OrderProvider>(create: (_) => _FakeOrders()),
      ],
      child: MaterialApp(home: CheckoutScreen(quotation: quotation)),
    ));

    expect(find.text("Pay K90.00"), findsOneWidget);
    expect(find.text("Airtel Money number"), findsOneWidget);

    await tester.tap(find.text("Debit / Credit Card"));
    await tester.pump();
    expect(find.text("Card number"), findsOneWidget);
    await tester.tap(find.text("Pay K90.00"));
    await tester.pump();
    expect(find.text("Enter a valid card number"), findsOneWidget);

    await tester.tap(find.text("Cash on Delivery"));
    await tester.pump();
    expect(find.text("Place Order · K90.00"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FakeAuth extends ChangeNotifier implements AuthProvider {
  @override
  dynamic noSuchMethod(Invocation invocation) => null; // user → null: fields start empty
}

class _FakeOrders extends ChangeNotifier implements OrderProvider {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
