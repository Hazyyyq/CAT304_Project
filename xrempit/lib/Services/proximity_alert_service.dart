import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'fetch_report_service.dart';

class NearbyHotspot {
  final String docId;
  final String reportId;
  final String type;
  final String details;
  final String locationName;
  final String status;
  final LatLng coordinates;
  final double distanceKm;
  final DateTime? timestamp;

  const NearbyHotspot({
    required this.docId,
    required this.reportId,
    required this.type,
    required this.details,
    required this.locationName,
    required this.status,
    required this.coordinates,
    required this.distanceKm,
    this.timestamp,
  });
}

/// Service for Module 5.1.2: Spatial Proximity Tracking & 10 KM Geofencing.
class ProximityAlertService {
  /// Default alert radius specified in XRempit proposal (10 KM).
  static const double defaultAlertRadiusKm = 10.0;

  /// Earth's mean radius in kilometers for Haversine calculation.
  static const double _earthRadiusKm = 6371.0;

  /// Tracks report document IDs that have already alerted the user in this session
  /// so the driver is not spammed repeatedly by the same hotspot.
  final Set<String> _alertedReportIds = <String>{};

  /// Calculates the exact great-circle distance (in KM) between two GPS coordinates
  /// using the Haversine formula (Proposal Section 5.2).
  static double calculateHaversineDistanceKm(LatLng pointA, LatLng pointB) {
    final double dLat = _degreesToRadians(pointB.latitude - pointA.latitude);
    final double dLon = _degreesToRadians(pointB.longitude - pointA.longitude);

    final double lat1Rad = _degreesToRadians(pointA.latitude);
    final double lat2Rad = _degreesToRadians(pointB.latitude);

    final double a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(lat1Rad) *
            math.cos(lat2Rad) *
            math.pow(math.sin(dLon / 2), 2);

    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return _earthRadiusKm * c;
  }

  static double _degreesToRadians(double degrees) {
    return degrees * (math.pi / 180.0);
  }

  /// Checks whether an unresolved/pending report is still within the 24-hour
  /// public visibility window (Proposal Section 5.1.3 & 9.0).
  static bool isWithin24Hours(Timestamp? reportTimestamp) {
    if (reportTimestamp == null) {
      // Newly created reports with pending serverTimestamp are treated as active
      return true;
    }
    final DateTime reportTime = reportTimestamp.toDate();
    final Duration age = DateTime.now().difference(reportTime);
    return age.inHours < 24;
  }

  /// Ensures location permissions are granted and returns a continuous GPS stream
  /// so the app can track the driver's movement in real time.
  static Future<Stream<Position>?> getContinuousLocationStream({
    int distanceFilterMeters = 50,
  }) async {
    try {
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled()
          .timeout(const Duration(seconds: 3));
      if (!serviceEnabled) {
        debugPrint('ProximityAlertService: Location services are disabled.');
        return null;
      }

      LocationPermission permission = await Geolocator.checkPermission()
          .timeout(const Duration(seconds: 3));
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission()
            .timeout(const Duration(seconds: 8));
        if (permission == LocationPermission.denied) {
          debugPrint('ProximityAlertService: Location permission denied.');
          return null;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint(
          'ProximityAlertService: Location permission permanently denied.',
        );
        return null;
      }

      final LocationSettings locationSettings =
          (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
              ? AndroidSettings(
                  accuracy: LocationAccuracy.high,
                  distanceFilter: distanceFilterMeters,
                  intervalDuration: const Duration(seconds: 5),
                  foregroundNotificationConfig:
                      const ForegroundNotificationConfig(
                    notificationTitle: 'XRempit Live Safety Radar',
                    notificationText:
                        'Monitoring 10 KM hotspot proximity in the background',
                    enableWakeLock: true,
                    setOngoing: true,
                  ),
                )
              : LocationSettings(
                  accuracy: kIsWeb
                      ? LocationAccuracy.medium
                      : LocationAccuracy.high,
                  distanceFilter: distanceFilterMeters,
                );

      return Geolocator.getPositionStream(locationSettings: locationSettings);
    } catch (e) {
      debugPrint('ProximityAlertService: GPS stream unavailable: $e');
      return null;
    }
  }

  /// Filters Firestore report documents to find active hotspots within [radiusKm]
  /// of [userLocation], sorted from closest to farthest.
  List<NearbyHotspot> findHotspotsWithinRadius({
    required LatLng userLocation,
    required List<QueryDocumentSnapshot> reportDocs,
    double radiusKm = defaultAlertRadiusKm,
  }) {
    return findHotspotsFromEntries(
      userLocation: userLocation,
      entries: reportDocs.map(
        (doc) => (
          docId: doc.id,
          data: doc.data() as Map<String, dynamic>? ?? <String, dynamic>{},
        ),
      ),
      radiusKm: radiusKm,
    );
  }

  List<NearbyHotspot> findHotspotsFromEntries({
    required LatLng userLocation,
    required Iterable<({String docId, Map<String, dynamic> data})> entries,
    double radiusKm = defaultAlertRadiusKm,
  }) {
    final List<NearbyHotspot> nearbyList = [];

    for (final entry in entries) {
      final data = entry.data;
      if (data.isEmpty) continue;

      final String status = (data['Status'] ?? '').toString();
      if (!isPublicMapVisibleStatus(status)) continue;

      final rawTime = data['Time'];
      final Timestamp? timestamp = rawTime is Timestamp ? rawTime : null;
      if (!isWithin24Hours(timestamp)) continue;

      final rawGeo = data['GeoPoint'];
      final GeoPoint? geoPoint = rawGeo is GeoPoint ? rawGeo : null;
      if (geoPoint == null) continue;

      // Ignore placeholder (0, 0) coordinates when reporter had GPS disabled
      if (geoPoint.latitude == 0 && geoPoint.longitude == 0) continue;

      final LatLng reportLatLng =
          LatLng(geoPoint.latitude, geoPoint.longitude);
      final double distanceKm =
          calculateHaversineDistanceKm(userLocation, reportLatLng);

      if (distanceKm <= radiusKm) {
        nearbyList.add(
          NearbyHotspot(
            docId: entry.docId,
            reportId: (data['ID'] ?? entry.docId).toString(),
            type: (data['Type'] ?? 'Illegal Racing').toString(),
            details: (data['Details'] ?? '').toString(),
            locationName: (data['Location'] ?? 'Pinned Location').toString(),
            status: status.isEmpty ? 'Pending' : status,
            coordinates: reportLatLng,
            distanceKm: distanceKm,
            timestamp: timestamp?.toDate(),
          ),
        );
      }
    }

    // Sort closest threats first
    nearbyList.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return nearbyList;
  }

  /// Returns only the newly encountered hotspots within 10 KM that haven't
  /// triggered a pop-up alert during the current session yet, and marks them alerted.
  List<NearbyHotspot> extractUnalertedHotspots(
      List<NearbyHotspot> currentNearby) {
    final List<NearbyHotspot> newlyEntered = [];

    for (final hotspot in currentNearby) {
      if (!_alertedReportIds.contains(hotspot.docId)) {
        _alertedReportIds.add(hotspot.docId);
        newlyEntered.add(hotspot);
      }
    }

    return newlyEntered;
  }

  /// Clears alert memory (useful when refreshing or testing alerts).
  void resetAlertHistory() {
    _alertedReportIds.clear();
  }
}
