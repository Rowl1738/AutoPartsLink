import '../core/utils/firestore_parsing.dart';

enum PaymentMethod { airtelMoney, tnmMpamba, card, cashOnDelivery }

/// PAID: money taken at checkout (or cash collected on completion).
/// PENDING: cash on delivery, not yet collected.
/// REFUNDED: a paid order that was later cancelled.
enum PaymentStatus { paid, pending, refunded }

const _methodApi = {
  PaymentMethod.airtelMoney: "AIRTEL_MONEY",
  PaymentMethod.tnmMpamba: "TNM_MPAMBA",
  PaymentMethod.card: "CARD",
  PaymentMethod.cashOnDelivery: "CASH_ON_DELIVERY",
};

const _statusApi = {
  PaymentStatus.paid: "PAID",
  PaymentStatus.pending: "PENDING",
  PaymentStatus.refunded: "REFUNDED",
};

String paymentMethodToApiString(PaymentMethod m) => _methodApi[m]!;
PaymentMethod paymentMethodFromString(String s) =>
    _methodApi.entries.firstWhere((e) => e.value == s.toUpperCase(), orElse: () => _methodApi.entries.last).key;

String paymentStatusToApiString(PaymentStatus s) => _statusApi[s]!;
PaymentStatus paymentStatusFromString(String s) =>
    _statusApi.entries.firstWhere((e) => e.value == s.toUpperCase(), orElse: () => _statusApi.entries.elementAt(1)).key;

String paymentMethodLabel(PaymentMethod m) => switch (m) {
      PaymentMethod.airtelMoney => "Airtel Money",
      PaymentMethod.tnmMpamba => "TNM Mpamba",
      PaymentMethod.card => "Debit / Credit Card",
      PaymentMethod.cashOnDelivery => "Cash on Delivery",
    };

String paymentStatusLabel(PaymentStatus s, PaymentMethod m) => switch (s) {
      PaymentStatus.paid => "Paid",
      PaymentStatus.pending => m == PaymentMethod.cashOnDelivery ? "Pay on delivery" : "Pending",
      PaymentStatus.refunded => "Refunded",
    };

bool isMobileMoney(PaymentMethod m) => m == PaymentMethod.airtelMoney || m == PaymentMethod.tnmMpamba;

/// The payment snapshot stored on an order (orders/{id}.payment).
/// Only a masked account is kept — never a full card number or CVV.
class Payment {
  final PaymentMethod method;
  final PaymentStatus status;
  final double amount;

  /// Gateway transaction reference, e.g. "TXN-8F3K2Q9ZLM"; empty for cash.
  final String reference;

  /// What was charged, masked: "•••• 4242 (Visa)", "099•••4567".
  final String account;
  final DateTime? paidAt;
  final DateTime? refundedAt;

  const Payment({
    required this.method,
    required this.status,
    required this.amount,
    this.reference = "",
    this.account = "",
    this.paidAt,
    this.refundedAt,
  });

  factory Payment.fromMap(Map<String, dynamic> data) => Payment(
        method: paymentMethodFromString(data["method"] ?? ""),
        status: paymentStatusFromString(data["status"] ?? ""),
        amount: toDouble(data["amount"]),
        reference: data["reference"] ?? "",
        account: data["account"] ?? "",
        paidAt: toDateTimeOrNull(data["paidAt"]),
        refundedAt: toDateTimeOrNull(data["refundedAt"]),
      );

  /// Timestamps are written by the service (Firestore Timestamps), not here.
  Map<String, dynamic> toMap() => {
        "method": paymentMethodToApiString(method),
        "status": paymentStatusToApiString(status),
        "amount": amount,
        "reference": reference,
        "account": account,
      };
}
