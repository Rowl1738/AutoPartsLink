import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_error.dart';
import '../../core/utils/geo.dart';
import '../../services/location_service.dart';
import '../../widgets/app_map.dart';

/// Supplier taps the map (or uses the device's location) to place their shop.
/// Pops with the chosen [LatLng].
class PickLocationScreen extends StatefulWidget {
  final LatLng? initial;
  const PickLocationScreen({super.key, this.initial});

  @override
  State<PickLocationScreen> createState() => _PickLocationScreenState();
}

class _PickLocationScreenState extends State<PickLocationScreen> {
  final _controller = MapController();
  late LatLng? _point = widget.initial;
  bool _locating = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    try {
      final here = await LocationService().current();
      if (!mounted) return;
      setState(() => _point = here);
      _controller.move(here, 16);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Shop Location")),
      body: Column(
        children: [
          Expanded(
            child: AppMap(
              controller: _controller,
              options: MapOptions(
                initialCenter: widget.initial ?? malawiCenter,
                initialZoom: widget.initial == null ? malawiZoom : 16,
                minZoom: 3,
                maxZoom: 18,
                onTap: (_, point) => setState(() => _point = point),
              ),
              layers: [
                if (_point != null)
                  MarkerLayer(
                    markers: [
                      Marker(point: _point!, width: 48, height: 48, alignment: Alignment.topCenter, child: const MapPin(size: 48)),
                    ],
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    "Zoom in and tap your shop's exact spot. Customers will see this pin, so use your business address.",
                    style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _locating ? null : _useMyLocation,
                    icon: const Icon(Icons.my_location),
                    label: Text(_locating ? "Finding you…" : "I'm at my shop now"),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: _point == null ? null : () => Navigator.of(context).pop(_point),
                    child: const Text("Use This Location"),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
