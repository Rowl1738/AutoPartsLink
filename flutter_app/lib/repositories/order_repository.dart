import '../core/utils/app_error.dart';
import '../models/order.dart';
import '../models/payment.dart';
import '../models/rating.dart';
import '../services/order_service.dart';
import '../services/payment_service.dart';
import '../services/rating_service.dart';

class OrderRepository {
  final _orderService = OrderService();
  final _ratingService = RatingService();
  final _paymentService = PaymentService();

  Future<List<Order>> listOrders() => _orderService.listOrders();
  Future<Order> getOrder(String id) => _orderService.getOrder(id);

  /// Charges the customer (simulated gateway), then creates the order with
  /// the payment recorded on it.
  Future<Order> checkout({
    required String quotationId,
    required double amount,
    required String fulfilmentMethod,
    String deliveryAddress = "",
    required PaymentDetails payment,
  }) async {
    final receipt = await _paymentService.charge(payment, amount: amount);
    try {
      return await _orderService.acceptQuotation(
        quotationId: quotationId, fulfilmentMethod: fulfilmentMethod, deliveryAddress: deliveryAddress, payment: receipt,
      );
    } catch (e) {
      if (receipt.status != PaymentStatus.paid) rethrow;
      // Charged but no order: a real integration voids the charge here.
      throw AppException("${friendlyErrorMessage(e, fallback: "The order couldn't be placed.")} "
          "Your payment (${receipt.reference}) has been reversed.");
    }
  }

  Future<Order> updateStatus(String orderId, {required String status, String note = ""}) =>
      _orderService.updateStatus(orderId, status: status, note: note);

  Future<Rating?> ratingForOrder(String orderId) => _ratingService.ratingForOrder(orderId);

  Future<Rating> rateOrder({required String orderId, required int score, String? reviewTitle, String? reviewBody}) =>
      _ratingService.rateOrder(orderId: orderId, score: score, reviewTitle: reviewTitle, reviewBody: reviewBody);
}
