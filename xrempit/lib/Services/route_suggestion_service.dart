import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../Models/police_station.dart';
import 'proximity_alert_service.dart';

class SuggestedDispatchRoute {
  final PoliceStation station;
  final List<LatLng> points;
  final double distanceKm;
  final int etaMinutes;
  final bool isFallbackDirectLine;

  const SuggestedDispatchRoute({
    required this.station,
    required this.points,
    required this.distanceKm,
    required this.etaMinutes,
    required this.isFallbackDirectLine,
  });
}

class RouteSuggestionService {
  final http.Client _client;
  final Map<String, SuggestedDispatchRoute> _cache = {};

  RouteSuggestionService({http.Client? httpClient})
      : _client = httpClient ?? http.Client();

  static bool _isSafeCoordinate(double lat, double lng) {
    if (!lat.isFinite || !lng.isFinite) return false;
    if (lat == 0 && lng == 0) return false;
    return lat >= -80.0 && lat <= 80.0 && lng >= -180.0 && lng <= 180.0;
  }

  Future<SuggestedDispatchRoute> getSuggestedRoute({
    required PoliceStation station,
    required LatLng destination,
  }) {
    final cacheKey =
        'police:${station.id}:${destination.latitude.toStringAsFixed(4)},${destination.longitude.toStringAsFixed(4)}';
    return _resolveRoute(
      station: station,
      origin: station.coordinates,
      destination: destination,
      cacheKey: cacheKey,
    );
  }

  Future<SuggestedDispatchRoute> getCivilianRouteToNearestStation(
    LatLng userLocation,
  ) {
    final station = findNearestPoliceStation(userLocation);
    final cacheKey =
        'civilian:${station.id}:${userLocation.latitude.toStringAsFixed(4)},${userLocation.longitude.toStringAsFixed(4)}';
    return _resolveRoute(
      station: station,
      origin: userLocation,
      destination: station.coordinates,
      cacheKey: cacheKey,
    );
  }

  Future<SuggestedDispatchRoute> getOfficerRouteToCase({
    required LatLng officerLocation,
    required LatLng caseLocation,
  }) {
    final station = findNearestPoliceStation(caseLocation);
    final cacheKey =
        'officer:${officerLocation.latitude.toStringAsFixed(4)},${officerLocation.longitude.toStringAsFixed(4)}->'
        '${caseLocation.latitude.toStringAsFixed(4)},${caseLocation.longitude.toStringAsFixed(4)}';
    return _resolveRoute(
      station: station,
      origin: officerLocation,
      destination: caseLocation,
      cacheKey: cacheKey,
    );
  }

  Future<SuggestedDispatchRoute> _resolveRoute({
    required PoliceStation station,
    required LatLng origin,
    required LatLng destination,
    required String cacheKey,
  }) async {
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    // shortcut: public OSRM demo endpoint is rate-limited, swap to self-hosted OSRM or Directions API at scale.
    final uri = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/'
      '${origin.longitude},${origin.latitude};'
      '${destination.longitude},${destination.latitude}'
      '?overview=simplified&geometries=geojson',
    );

    try {
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final routes = decoded['routes'];
          if (routes is List && routes.isNotEmpty && routes.first is Map) {
            final firstRoute = Map<String, dynamic>.from(routes.first as Map);
            final geometry = firstRoute['geometry'];
            final rawCoords =
                geometry is Map ? geometry['coordinates'] : null;

            if (rawCoords is List && rawCoords.length >= 2) {
              final points = <LatLng>[];
              for (final pair in rawCoords) {
                if (pair is List && pair.length >= 2) {
                  final lng = (pair[0] as num?)?.toDouble();
                  final lat = (pair[1] as num?)?.toDouble();
                  if (lat != null &&
                      lng != null &&
                      _isSafeCoordinate(lat, lng)) {
                    points.add(LatLng(lat, lng));
                  }
                }
              }

              if (points.length >= 2) {
                final distMeters =
                    (firstRoute['distance'] as num?)?.toDouble() ?? 0.0;
                final durSeconds =
                    (firstRoute['duration'] as num?)?.toDouble() ?? 0.0;
                final distanceKm = distMeters > 0
                    ? distMeters / 1000.0
                    : ProximityAlertService.calculateHaversineDistanceKm(
                        origin,
                        destination,
                      );
                final etaMinutes = durSeconds > 0
                    ? math.max(1, (durSeconds / 60.0).ceil())
                    : math.max(1, ((distanceKm / 45.0) * 60.0).ceil());

                final resolved = SuggestedDispatchRoute(
                  station: station,
                  points: points,
                  distanceKm: distanceKm,
                  etaMinutes: etaMinutes,
                  isFallbackDirectLine: false,
                );
                _cache[cacheKey] = resolved;
                return resolved;
              }
            }
          }
        }
      }
    } catch (_) {
      // Fall back cleanly to direct line below.
    }

    final fallbackDistanceKm =
        ProximityAlertService.calculateHaversineDistanceKm(origin, destination);
    return SuggestedDispatchRoute(
      station: station,
      points: [origin, destination],
      distanceKm: fallbackDistanceKm,
      etaMinutes: math.max(1, ((fallbackDistanceKm / 45.0) * 60.0).ceil()),
      isFallbackDirectLine: true,
    );
  }
}
