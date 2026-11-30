import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import '../core/constants/app_constants.dart';
import '../core/theme/app_theme.dart';

/// The app's base map: OpenStreetMap tiles plus the attribution their licence
/// requires. Screens add their own marker layers through [layers].
class AppMap extends StatelessWidget {
  final MapOptions options;
  final MapController? controller;
  final List<Widget> layers;

  const AppMap({super.key, required this.options, this.controller, this.layers = const []});

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: controller,
      options: options,
      children: [
        TileLayer(
          urlTemplate: "https://tile.openstreetmap.org/{z}/{x}/{y}.png",
          userAgentPackageName: AppConstants.mapUserAgent,
          maxNativeZoom: 19,
        ),
        ...layers,
        const SimpleAttributionWidget(source: Text("OpenStreetMap contributors")),
      ],
    );
  }
}

class MapPin extends StatelessWidget {
  final Color color;
  final double size;
  const MapPin({super.key, this.color = AppColors.primary, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return Icon(Icons.location_on, size: size, color: color, shadows: const [Shadow(color: Colors.white, blurRadius: 6)]);
  }
}
