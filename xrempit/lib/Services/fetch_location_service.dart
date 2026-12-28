import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';

Future<Position?> getCurrentLocation() async {
  try {
    final bool serviceEnabled = await Geolocator.isLocationServiceEnabled()
        .timeout(const Duration(seconds: 3));
    if (!serviceEnabled) {
      debugPrint("Location services are disabled.");
      return null;
    }

    LocationPermission permission = await Geolocator.checkPermission()
        .timeout(const Duration(seconds: 3));
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission()
          .timeout(const Duration(seconds: 8));
      if (permission == LocationPermission.denied) {
        debugPrint("Location permission denied.");
        return null;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      debugPrint("Location permission permanently denied.");
      return null;
    }

    return await Geolocator.getCurrentPosition(
      locationSettings: LocationSettings(
        accuracy: kIsWeb ? LocationAccuracy.medium : LocationAccuracy.high,
        timeLimit: Duration(seconds: kIsWeb ? 3 : 5),
      ),
    ).timeout(Duration(seconds: kIsWeb ? 4 : 6));
  } catch (e) {
    debugPrint("Error getting current position: $e");
    if (!kIsWeb) {
      try {
        return await Geolocator.getLastKnownPosition()
            .timeout(const Duration(seconds: 2));
      } catch (_) {
        return null;
      }
    }
    return null;
  }
}

GeoPoint positionToGeoPoint(Position position) {
  return GeoPoint(position.latitude, position.longitude);
}