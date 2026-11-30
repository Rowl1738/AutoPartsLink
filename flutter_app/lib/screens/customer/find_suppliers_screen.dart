import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_error.dart';
import '../../core/utils/geo.dart';
import '../../models/supplier_listing.dart';
import '../../providers/supplier_provider.dart';
import '../../services/location_service.dart';
import '../../widgets/rating_stars.dart';
import '../../widgets/supplier_map.dart';
import 'supplier_detail_screen.dart';

class FindSuppliersScreen extends StatefulWidget {
  const FindSuppliersScreen({super.key});

  @override
  State<FindSuppliersScreen> createState() => _FindSuppliersScreenState();
}

class _FindSuppliersScreenState extends State<FindSuppliersScreen> {
  final _search = TextEditingController();
  bool _showMap = false;
  bool _locating = false;

  /// Kept in memory only, never saved to the customer's account.
  LatLng? _myLocation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<SupplierProvider>().loadSuppliers());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _findNearMe() async {
    setState(() => _locating = true);
    try {
      final here = await LocationService().current();
      if (mounted) setState(() => _myLocation = here);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SupplierProvider>();
    final suppliers = sortByDistance(provider.suppliers, _myLocation);
    return Scaffold(
      appBar: AppBar(title: const Text("Find Suppliers")),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                hintText: "Search by business name or location",
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          context.read<SupplierProvider>().loadSuppliers();
                          setState(() {});
                        },
                      ),
              ),
              onSubmitted: (v) => context.read<SupplierProvider>().loadSuppliers(search: v),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text("List"), icon: Icon(Icons.list)),
                    ButtonSegment(value: true, label: Text("Map"), icon: Icon(Icons.map_outlined)),
                  ],
                  selected: {_showMap},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _showMap = s.first),
                ),
                TextButton.icon(
                  onPressed: _locating ? null : _findNearMe,
                  icon: const Icon(Icons.my_location, size: 18),
                  label: Text(_locating ? "Finding you…" : "Near me"),
                ),
              ],
            ),
          ),
          Expanded(
            child: provider.loading
                ? const Center(child: CircularProgressIndicator())
                : suppliers.isEmpty
                    ? const Center(child: Text("No suppliers found.", style: TextStyle(color: AppColors.textSecondary)))
                    : _showMap
                        ? SupplierMap(suppliers: suppliers, myLocation: _myLocation, cardBuilder: _card)
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: suppliers.length,
                            itemBuilder: (context, index) => _card(suppliers[index]),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _card(SupplierListing s) => _SupplierCard(
        supplier: s,
        distance: _myLocation == null || s.location == null ? null : distanceKm(_myLocation!, s.location!),
      );
}

class _SupplierCard extends StatelessWidget {
  final SupplierListing supplier;
  final double? distance;
  const _SupplierCard({required this.supplier, this.distance});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SupplierDetailScreen(supplierId: supplier.id))),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                  child: const Icon(Icons.storefront, color: AppColors.primary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(supplier.displayName, style: const TextStyle(fontWeight: FontWeight.w700))),
                          if (supplier.isVerified) const Icon(Icons.verified, size: 16, color: AppColors.success),
                        ],
                      ),
                      if (supplier.address.isNotEmpty)
                        Text(supplier.address, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                      if (distance != null)
                        Text(formatDistance(distance!), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.primary)),
                      const SizedBox(height: 4),
                      RatingStars(rating: supplier.averageRating),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
