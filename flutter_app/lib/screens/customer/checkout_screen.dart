import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/order.dart';
import '../../models/payment.dart';
import '../../models/quotation.dart';
import '../../providers/auth_provider.dart';
import '../../providers/order_provider.dart';
import '../../services/payment_service.dart';

/// Accepting a quotation: choose fulfilment, choose how to pay, pay.
/// Pops with the created [Order] on success.
class CheckoutScreen extends StatefulWidget {
  final Quotation quotation;
  const CheckoutScreen({super.key, required this.quotation});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _form = GlobalKey<FormState>();
  FulfilmentMethod _fulfilment = FulfilmentMethod.delivery;
  PaymentMethod _method = PaymentMethod.airtelMoney;
  late final _address = TextEditingController(text: context.read<AuthProvider>().user?.address ?? "");
  late final _phone = TextEditingController(text: context.read<AuthProvider>().user?.phone ?? "");
  final _cardNumber = TextEditingController();
  final _expiry = TextEditingController();
  final _cvv = TextEditingController();
  final _cardName = TextEditingController();
  bool _paying = false;
  String? _error;

  double get _total => widget.quotation.totalAmount;

  @override
  void dispose() {
    for (final c in [_address, _phone, _cardNumber, _expiry, _cvv, _cardName]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pay() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    setState(() => _paying = true);
    final provider = context.read<OrderProvider>();
    final order = await provider.checkout(
      quotationId: widget.quotation.id,
      amount: _total,
      fulfilmentMethod: _fulfilment == FulfilmentMethod.delivery ? "DELIVERY" : "COLLECTION",
      deliveryAddress: _fulfilment == FulfilmentMethod.delivery ? _address.text.trim() : "",
      payment: PaymentDetails(
        method: _method,
        phone: _phone.text,
        cardNumber: _cardNumber.text,
        cardExpiry: _expiry.text,
        cardCvv: _cvv.text,
        cardName: _cardName.text,
      ),
    );
    if (!mounted) return;
    if (order != null) {
      Navigator.of(context).pop(order);
    } else {
      setState(() {
        _paying = false;
        _error = provider.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.quotation;
    return PopScope(
      canPop: !_paying, // don't abandon a payment mid-flight
      child: Scaffold(
        appBar: AppBar(title: const Text("Checkout")),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              _summary(q),
              const SizedBox(height: 24),
              _heading("Fulfilment"),
              SegmentedButton<FulfilmentMethod>(
                segments: const [
                  ButtonSegment(value: FulfilmentMethod.delivery, label: Text("Delivery"), icon: Icon(Icons.local_shipping_outlined)),
                  ButtonSegment(value: FulfilmentMethod.collection, label: Text("Collection"), icon: Icon(Icons.storefront_outlined)),
                ],
                selected: {_fulfilment},
                onSelectionChanged: _paying ? null : (s) => setState(() => _fulfilment = s.first),
              ),
              if (_fulfilment == FulfilmentMethod.delivery) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _address,
                  enabled: !_paying,
                  decoration: const InputDecoration(labelText: "Delivery address", prefixIcon: Icon(Icons.location_on_outlined)),
                  validator: (v) => (v ?? "").trim().isEmpty ? "Delivery address is required" : null,
                ),
              ],
              const SizedBox(height: 24),
              _heading("Payment method"),
              for (final m in PaymentMethod.values) _methodTile(m),
              const SizedBox(height: 12),
              ..._detailsFields(),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppColors.error.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.error_outline, color: AppColors.error, size: 20),
                      const SizedBox(width: 10),
                      Expanded(child: Text(_error!, style: const TextStyle(color: AppColors.error))),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _paying ? null : _pay,
                child: _paying
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                          const SizedBox(width: 12),
                          Text(_method == PaymentMethod.cashOnDelivery ? "Placing order…" : "Processing payment…"),
                        ],
                      )
                    : Text(_method == PaymentMethod.cashOnDelivery
                        ? "Place Order · K${_total.toStringAsFixed(2)}"
                        : "Pay K${_total.toStringAsFixed(2)}"),
              ),
              const SizedBox(height: 12),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.science_outlined, size: 14, color: AppColors.textSecondary),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text("Test mode: payments are simulated and no money is moved.",
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summary(Quotation q) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(q.supplierName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              if (q.expectedFulfilmentDays != null)
                Text("Ready in about ${q.expectedFulfilmentDays} day${q.expectedFulfilmentDays == 1 ? '' : 's'}",
                    style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
              const SizedBox(height: 10),
              for (final item in q.items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(child: Text("${item.partName} × ${item.quantity}", style: const TextStyle(fontSize: 13.5))),
                      Text("K${item.subtotal.toStringAsFixed(2)}", style: const TextStyle(fontSize: 13.5)),
                    ],
                  ),
                ),
              const Divider(height: 20),
              Row(
                children: [
                  const Expanded(child: Text("Total", style: TextStyle(fontWeight: FontWeight.w700))),
                  Text("K${_total.toStringAsFixed(2)}",
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: AppColors.primary)),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      );

  Widget _methodTile(PaymentMethod m) {
    final selected = _method == m;
    final (icon, subtitle) = switch (m) {
      PaymentMethod.airtelMoney => (Icons.phone_android, "Approve the payment on your phone"),
      PaymentMethod.tnmMpamba => (Icons.phone_android, "Approve the payment on your phone"),
      PaymentMethod.card => (Icons.credit_card, "Visa or Mastercard"),
      PaymentMethod.cashOnDelivery => (
          Icons.payments_outlined,
          _fulfilment == FulfilmentMethod.delivery ? "Pay the driver when your parts arrive" : "Pay at the supplier when you collect"
        ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: selected ? AppColors.primary : AppColors.border, width: selected ? 1.6 : 1),
        ),
        child: RadioListTile<PaymentMethod>(
          value: m,
          // ignore: deprecated_member_use
          groupValue: _method,
          // ignore: deprecated_member_use
          onChanged: _paying ? null : (v) => setState(() => _method = v!),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          secondary: Icon(icon, color: selected ? AppColors.primary : AppColors.textSecondary),
          title: Text(paymentMethodLabel(m), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
          subtitle: Text(subtitle, style: const TextStyle(fontSize: 12.5)),
        ),
      ),
    );
  }

  List<Widget> _detailsFields() {
    switch (_method) {
      case PaymentMethod.airtelMoney:
      case PaymentMethod.tnmMpamba:
        return [
          TextFormField(
            key: ValueKey(_method), // re-validate against the new network's prefix
            controller: _phone,
            enabled: !_paying,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r"[0-9+ ]"))],
            decoration: InputDecoration(
              labelText: "${paymentMethodLabel(_method)} number",
              hintText: _method == PaymentMethod.airtelMoney ? "0991 234 567" : "0881 234 567",
              prefixIcon: const Icon(Icons.phone_outlined),
            ),
            validator: (v) => PaymentService.mobileError(_method, v ?? ""),
          ),
        ];
      case PaymentMethod.card:
        return [
          TextFormField(
            controller: _cardNumber,
            enabled: !_paying,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(19), _CardNumberFormatter()],
            decoration: const InputDecoration(labelText: "Card number", hintText: "4242 4242 4242 4242", prefixIcon: Icon(Icons.credit_card)),
            validator: (v) => PaymentService.cardNumberError(v ?? ""),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _expiry,
                  enabled: !_paying,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4), _ExpiryFormatter()],
                  decoration: const InputDecoration(labelText: "Expiry", hintText: "MM/YY"),
                  validator: (v) => PaymentService.expiryError(v ?? ""),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _cvv,
                  enabled: !_paying,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                  decoration: const InputDecoration(labelText: "CVV"),
                  validator: (v) => PaymentService.cvvError(v ?? ""),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _cardName,
            enabled: !_paying,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: "Name on card"),
            validator: (v) => (v ?? "").trim().isEmpty ? "Enter the name on the card" : null,
          ),
        ];
      case PaymentMethod.cashOnDelivery:
        return [
          Text(
            "Have K${_total.toStringAsFixed(2)} ready. The supplier marks the order paid when they receive the cash.",
            style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
        ];
    }
  }
}

/// "4242424242424242" → "4242 4242 4242 4242"
class _CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(" ", "");
    final out = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && i % 4 == 0) out.write(" ");
      out.write(digits[i]);
    }
    final text = out.toString();
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// "1228" → "12/28"
class _ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll("/", "");
    final text = digits.length > 2 ? "${digits.substring(0, 2)}/${digits.substring(2)}" : digits;
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}
