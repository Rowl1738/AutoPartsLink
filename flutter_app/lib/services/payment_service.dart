import 'dart:math';
import '../core/utils/app_error.dart';
import '../models/payment.dart';

/// Details the customer typed at checkout. Held in memory only for the
/// duration of the charge — never written to Firestore.
class PaymentDetails {
  final PaymentMethod method;
  final String phone;
  final String cardNumber;
  final String cardExpiry; // MM/YY
  final String cardCvv;
  final String cardName;

  const PaymentDetails({
    required this.method,
    this.phone = "",
    this.cardNumber = "",
    this.cardExpiry = "",
    this.cardCvv = "",
    this.cardName = "",
  });
}

/// SIMULATED payment gateway. No money moves and nothing leaves the device:
/// it validates the details, waits like a real gateway would, and returns a
/// receipt. Swap this class for a real integration (behind a Cloud Function
/// that holds the secret key and confirms via webhook) to go live.
///
/// Test cases for demos:
///   • card 4000 0000 0000 0002 → declined
///   • any mobile number ending in 0000 → insufficient funds
class PaymentService {
  static const declinedCard = "4000000000000002";
  final Duration latency;
  final Random _random;

  PaymentService({this.latency = const Duration(seconds: 2), Random? random}) : _random = random ?? Random.secure();

  /// Returns the [Payment] to store on the order. Cash on delivery isn't
  /// charged: it comes back PENDING with no reference.
  Future<Payment> charge(PaymentDetails details, {required double amount}) async {
    if (amount <= 0) throw const AppException("Nothing to pay for this order.");

    if (details.method == PaymentMethod.cashOnDelivery) {
      return Payment(method: details.method, status: PaymentStatus.pending, amount: amount);
    }

    // Validate before "contacting" the gateway, like a real SDK would.
    final account = switch (details.method) {
      PaymentMethod.card => _validateCard(details),
      _ => _validateMobile(details),
    };

    await Future.delayed(latency);

    if (details.method == PaymentMethod.card && _digits(details.cardNumber) == declinedCard) {
      throw const AppException("Your card was declined. Try another card or payment method.");
    }
    if (isMobileMoney(details.method) && _digits(details.phone).endsWith("0000")) {
      throw AppException("${paymentMethodLabel(details.method)} payment failed: insufficient funds.");
    }

    return Payment(
      method: details.method,
      status: PaymentStatus.paid,
      amount: amount,
      reference: "TXN-${_randomRef(10)}",
      account: account,
    );
  }

  String _randomRef(int length) {
    const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    return List.generate(length, (_) => chars[_random.nextInt(chars.length)]).join();
  }

  static String _digits(String s) => s.replaceAll(RegExp(r"\D"), "");

  // ---------- validation (also used by the checkout form) ----------

  /// Malawi mobile numbers: 0XXXXXXXXX or +265XXXXXXXXX. Airtel numbers
  /// start 09…, TNM numbers start 08….
  static String? mobileError(PaymentMethod method, String phone) {
    var d = _digits(phone);
    if (d.startsWith("265")) d = "0${d.substring(3)}";
    if (d.length != 10 || !d.startsWith("0")) return "Enter a 10-digit number, e.g. 0991234567";
    if (method == PaymentMethod.airtelMoney && !d.startsWith("09")) return "Airtel Money numbers start with 09";
    if (method == PaymentMethod.tnmMpamba && !d.startsWith("08")) return "TNM Mpamba numbers start with 08";
    return null;
  }

  static String? cardNumberError(String number) {
    final d = _digits(number);
    if (d.length < 13 || d.length > 19) return "Enter a valid card number";
    if (!_luhn(d)) return "This card number isn't valid";
    return null;
  }

  static String? expiryError(String expiry, {DateTime? now}) {
    final m = RegExp(r"^(\d{2})\s*/\s*(\d{2})$").firstMatch(expiry.trim());
    if (m == null) return "Use MM/YY";
    final month = int.parse(m[1]!), year = 2000 + int.parse(m[2]!);
    if (month < 1 || month > 12) return "Invalid month";
    final today = now ?? DateTime.now();
    // A card is valid through the last day of its expiry month.
    if (!today.isBefore(DateTime(year, month + 1))) return "This card has expired";
    return null;
  }

  static String? cvvError(String cvv) => RegExp(r"^\d{3,4}$").hasMatch(cvv.trim()) ? null : "3 or 4 digits";

  static String cardBrand(String number) {
    final d = _digits(number);
    if (d.startsWith("4")) return "Visa";
    if (RegExp(r"^(5[1-5]|2[2-7])").hasMatch(d)) return "Mastercard";
    return "Card";
  }

  String _validateMobile(PaymentDetails details) {
    final error = mobileError(details.method, details.phone);
    if (error != null) throw AppException(error);
    var d = _digits(details.phone);
    if (d.startsWith("265")) d = "0${d.substring(3)}";
    return "${d.substring(0, 3)}•••${d.substring(d.length - 4)}";
  }

  String _validateCard(PaymentDetails details) {
    final error = cardNumberError(details.cardNumber) ??
        expiryError(details.cardExpiry) ??
        cvvError(details.cardCvv) ??
        (details.cardName.trim().isEmpty ? "Enter the name on the card" : null);
    if (error != null) throw AppException(error);
    final d = _digits(details.cardNumber);
    return "•••• ${d.substring(d.length - 4)} (${cardBrand(d)})";
  }

  static bool _luhn(String digits) {
    var sum = 0;
    for (var i = 0; i < digits.length; i++) {
      var n = int.parse(digits[digits.length - 1 - i]);
      if (i.isOdd) {
        n *= 2;
        if (n > 9) n -= 9;
      }
      sum += n;
    }
    return sum % 10 == 0;
  }
}
