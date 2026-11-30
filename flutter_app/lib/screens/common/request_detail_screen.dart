import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/order.dart';
import '../../models/price_insight.dart';
import '../../models/procurement_request.dart';
import '../../models/quotation.dart';
import '../../models/user.dart';
import '../../providers/auth_provider.dart';
import '../../providers/price_provider.dart';
import '../../providers/procurement_provider.dart';
import '../../providers/quotation_provider.dart';
import '../../widgets/fair_price_label.dart';
import '../../widgets/status_chip.dart';
import '../customer/checkout_screen.dart';
import '../supplier/submit_quotation_screen.dart';
import 'order_detail_screen.dart';

class RequestDetailScreen extends StatefulWidget {
  final String requestId;
  const RequestDetailScreen({super.key, required this.requestId});

  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen> {
  ProcurementRequest? _request;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final procurementProvider = context.read<ProcurementProvider>();
    final quotationProvider = context.read<QuotationProvider>();
    final priceProvider = context.read<PriceProvider>();
    final isCustomer = context.read<AuthProvider>().user?.role == UserRole.customer;
    final request = await procurementProvider.getRequest(widget.requestId);
    if (!mounted) return;
    await quotationProvider.loadQuotations();
    if (!mounted) return;
    setState(() {
      _request = request;
      _loading = false;
    });
    // Customers only (suppliers must not see each other's prices), and after
    // the page shows: indicators appear when ready.
    if (isCustomer && request != null) await priceProvider.loadFor(request);
  }

  Future<void> _acceptQuotation(Quotation quotation) async {
    final order = await Navigator.of(context).push<Order>(
      MaterialPageRoute(builder: (_) => CheckoutScreen(quotation: quotation)),
    );
    if (order == null || !mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: order.id)));
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    return Scaffold(
      appBar: AppBar(title: const Text("Request Details")),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _request == null
              ? const Center(child: Text("Request not found."))
              : RefreshIndicator(onRefresh: _load, child: _buildBody(_request!, user)),
    );
  }

  Widget _buildBody(ProcurementRequest request, AppUser? user) {
    final quotations = context.watch<QuotationProvider>().forRequest(request.id);
    final myQuotation = user?.role == UserRole.supplier
        ? quotations.where((q) => q.supplierId == user!.id).cast<Quotation?>().firstWhere((q) => true, orElse: () => null)
        : null;
    final prices = context.watch<PriceProvider>();
    final showPrices = user?.role == UserRole.customer;
    final canAcceptQuotations = request.status == RequestStatus.open || request.status == RequestStatus.quotationsReceived;
    final canSupplierQuote = user?.role == UserRole.supplier && myQuotation == null && canAcceptQuotations;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                "${request.vehicleMake} ${request.vehicleModel} (${request.vehicleYear})",
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
              ),
            ),
            StatusChip(
              label: requestStatusLabel(request.status),
              color: requestStatusColor(requestStatusToApiString(request.status)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text("Requested by ${request.customerName} · ${DateFormat.yMMMd().format(request.createdAt)}",
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
        if (request.description.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(request.description),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            Chip(avatar: const Icon(Icons.priority_high, size: 16), label: Text(urgencyLabel(request.urgency))),
            if (request.preferredLocation.isNotEmpty)
              Chip(avatar: const Icon(Icons.location_on_outlined, size: 16), label: Text(request.preferredLocation)),
          ],
        ),
        const SizedBox(height: 24),
        const Text("Parts needed", style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 10),
        ...request.items.map((item) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(item.partName),
                subtitle: Text([
                  if (item.partNumber.isNotEmpty) "Part #${item.partNumber}",
                  if (item.description.isNotEmpty) item.description,
                ].join(" · ")),
                trailing: Text("x${item.quantity}", style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            )),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text("Quotations", style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            if (canSupplierQuote)
              FilledButton.icon(
                onPressed: () async {
                  final submitted = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(builder: (_) => SubmitQuotationScreen(request: request)),
                  );
                  if (submitted == true) _load();
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text("Submit Quotation"),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (showPrices && quotations.any((q) => q.status == QuotationStatus.submitted) && prices.lacksHistory(request))
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              "Price comparisons appear here once ${PriceInsight.minSamples} recent orders include the same part for this vehicle.",
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
          ),
        if (quotations.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text("No quotations yet.", style: TextStyle(color: AppColors.textSecondary)),
          )
        else
          ...quotations.map((q) => _QuotationCard(
                quotation: q,
                canAccept: user?.role == UserRole.customer && canAcceptQuotations && q.status == QuotationStatus.submitted,
                onAccept: () => _acceptQuotation(q),
                insightFor: showPrices && q.status == QuotationStatus.submitted
                    ? (partName) => prices.insightFor(request, partName)
                    : null,
              )),
      ],
    );
  }
}

class _QuotationCard extends StatelessWidget {
  final Quotation quotation;
  final bool canAccept;
  final VoidCallback onAccept;

  /// Null when this viewer shouldn't see price comparisons.
  final PriceInsight? Function(String partName)? insightFor;

  const _QuotationCard({required this.quotation, required this.canAccept, required this.onAccept, this.insightFor});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(quotation.supplierName, style: const TextStyle(fontWeight: FontWeight.w700))),
                StatusChip(label: quotationStatusLabel(quotation.status), color: quotationStatusColor(quotation.status.name.toUpperCase())),
              ],
            ),
            const SizedBox(height: 8),
            for (final item in quotation.items) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  children: [
                    Expanded(child: Text("${item.partName} x${item.quantity}", style: const TextStyle(fontSize: 13))),
                    Text("K${item.subtotal.toStringAsFixed(2)}", style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              if (item.isAvailable && item.unitPrice > 0)
                if (insightFor?.call(item.partName) case final insight?)
                  FairPriceLabel(insight: insight, unitPrice: item.unitPrice),
            ],
            const Divider(height: 18),
            Row(
              children: [
                if (quotation.expectedFulfilmentDays != null)
                  Expanded(
                    child: Text("${quotation.expectedFulfilmentDays} day(s)", style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  ),
                Text("Total: K${quotation.totalAmount.toStringAsFixed(2)}", style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
            if (quotation.notes.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(quotation.notes, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            ],
            if (canAccept) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: onAccept,
                  child: const Text("Accept & Checkout"),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
