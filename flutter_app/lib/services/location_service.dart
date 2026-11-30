import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../core/utils/app_error.dart';

/// The device's current position. Only asked for when the user taps a button.
class LocationService {
  Future<LatLng> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const AppException("Location is turned off on this device.");
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.deniedForever) {
        throw const AppException("Location access is blocked. Allow it in your device or browser settings.");
      }
      if (permission == LocationPermission.denied) {
        throw const AppException("Location access is needed for this.");
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(timeLimit: Duration(seconds: 15)),
      );
      return LatLng(position.latitude, position.longitude);
    } on AppException {
      rethrow;
    } on TimeoutException {
      throw const AppException("Finding your location took too long. Please try again.");
    } catch (_) {
      throw const AppException("Couldn't get your location.");
    }
  }
}
