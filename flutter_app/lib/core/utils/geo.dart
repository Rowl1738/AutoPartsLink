import 'package:latlong2/latlong.dart';

/// Where maps open when there's nothing to show yet: the whole of Malawi.
const malawiCenter = LatLng(-13.25, 34.3);
const malawiZoom = 6.0;

/// A usable map point, or null when it's missing, out of range, or the
/// (0, 0) that an unset location is sometimes saved as.
LatLng? latLngOrNull(double? latitude, double? longitude) {
  if (latitude == null || longitude == null) return null;
  if (!latitude.isFinite || !longitude.isFinite) return null;
  if (latitude.abs() > 90 || longitude.abs() > 180) return null;
  if (latitude == 0 && longitude == 0) return null;
  return LatLng(latitude, longitude);
}

/// Straight-line distance; roads will be longer.
double distanceKm(LatLng a, LatLng b) => const Distance().as(LengthUnit.Meter, a, b) / 1000;

String formatDistance(double km) {
  if (km < 1) return "${(km * 1000 / 50).round() * 50} m away";
  return km < 10 ? "${km.toStringAsFixed(1)} km away" : "${km.round()} km away";
}
