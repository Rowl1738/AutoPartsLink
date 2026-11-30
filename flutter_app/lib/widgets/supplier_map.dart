import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/geo.dart';
import '../models/supplier_listing.dart';
import 'app_map.dart';

/// Suppliers as pins. Tapping a pin shows that supplier's card underneath.
class SupplierMap extends StatefulWidget {
  final List<SupplierListing> suppliers;
  final LatLng? myLocation;
  final Widget Function(SupplierListing supplier) cardBuilder;

  const SupplierMap({super.key, required this.suppliers, required this.cardBuilder, this.myLocation});

  @override
  State<SupplierMap> createState() => _SupplierMapState();
}

class _SupplierMapState extends State<SupplierMap> {
  String? _selectedId;

  @override
  Widget build(BuildContext context) {
    final placed = widget.suppliers.where((s) => s.location != null).toList();
    final missing = widget.suppliers.length - placed.length;
    final selected = placed.where((s) => s.id == _selectedId).firstOrNull;
    final me = widget.myLocation;
    final points = [for (final s in placed) s.location!, if (me != null) me];
    // The selected pin is drawn last, so it's on top of any overlapping ones.
    final ordered = [...placed.where((s) => s != selected), if (selected != null) selected];

    return Column(
      children: [
        // Above the map, not floating on it, so it can't cover a pin.
        if (missing > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              placed.isEmpty
                  ? "None of these suppliers have added a map location yet. Use the list to see them."
                  : "$missing supplier${missing == 1 ? " isn't" : "s aren't"} on the map yet. Use the list to see everyone.",
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
          ),
        Expanded(
          child: AppMap(
            // Re-frame the map when the results or my location change.
            key: ValueKey("${placed.map((s) => s.id).join(",")}|$me"),
            options: MapOptions(
              initialCenter: malawiCenter,
              initialZoom: malawiZoom,
              minZoom: 3,
              maxZoom: 18,
              initialCameraFit: points.isEmpty
                  ? null
                  : CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(56), maxZoom: 14),
              onTap: (_, __) => setState(() => _selectedId = null),
            ),
            layers: [
              MarkerLayer(
                markers: [
                  if (me != null)
                    Marker(
                      point: me,
                      width: 24,
                      height: 24,
                      child: Semantics(
                        label: "Your location",
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                          ),
                        ),
                      ),
                    ),
                  for (final s in ordered)
                    Marker(
                      point: s.location!,
                      width: 48,
                      height: 48,
                      alignment: Alignment.topCenter, // the pin's tip marks the spot
                      child: Semantics(
                        button: true,
                        selected: s == selected,
                        label: s.displayName,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _selectedId = s.id),
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: MapPin(
                              size: s == selected ? 48 : 40,
                              color: s == selected ? AppColors.secondary : AppColors.primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (selected != null)
          Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: widget.cardBuilder(selected)),
      ],
    );
  }
}
