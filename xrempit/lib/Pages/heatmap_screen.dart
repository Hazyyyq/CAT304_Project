// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../Services/fetch_location_service.dart';
import '../Services/firestore_service.dart';
import '../Services/proximity_alert_service.dart';

class HeatmapScreen extends StatefulWidget {
  const HeatmapScreen({super.key});

  @override
  State<HeatmapScreen> createState() => _HeatmapScreenState();
}

class _HeatmapScreenState extends State<HeatmapScreen> {
  static const LatLng _defaultCenter = LatLng(5.3542, 100.3008); // USM Penang

  final MapController _mapController = MapController();
  StreamSubscription<Position>? _positionSubscription;

  LatLng _currentUserLocation = _defaultCenter;
  bool _hasLiveGpsFix = false;
  bool _showGeofenceRadius = true;
  bool _isLocating = true;
  String? selectedReportId;

  @override
  void initState() {
    super.initState();
    _initLiveLocationTracking();
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  /// Generates a 72-point geographic circle of [radiusKm] around [center]
  /// so the 10 KM geofence ring renders crisply at every zoom level.
  List<LatLng> _buildGeofenceCirclePoints(
    LatLng center,
    double radiusKm, {
    int points = 72,
  }) {
    const double earthRadiusKm = 6371.0;
    final double latRad = center.latitude * (math.pi / 180.0);
    final double lonRad = center.longitude * (math.pi / 180.0);
    final double angularDistance = radiusKm / earthRadiusKm;

    final List<LatLng> ring = [];
    for (int i = 0; i <= points; i++) {
      final double bearing = (2 * math.pi * i) / points;
      final double pointLatRad = math.asin(
        math.sin(latRad) * math.cos(angularDistance) +
            math.cos(latRad) * math.sin(angularDistance) * math.cos(bearing),
      );
      final double pointLonRad = lonRad +
          math.atan2(
            math.sin(bearing) * math.sin(angularDistance) * math.cos(latRad),
            math.cos(angularDistance) -
                math.sin(latRad) * math.sin(pointLatRad),
          );

      ring.add(
        LatLng(
          pointLatRad * (180.0 / math.pi),
          pointLonRad * (180.0 / math.pi),
        ),
      );
    }
    return ring;
  }

  Future<void> _initLiveLocationTracking() async {
    final Position? initialPos = await getCurrentLocation();
    if (mounted) {
      setState(() {
        if (initialPos != null) {
          _currentUserLocation =
              LatLng(initialPos.latitude, initialPos.longitude);
          _hasLiveGpsFix = true;
        }
        _isLocating = false;
      });
    }

    final Stream<Position>? stream =
        await ProximityAlertService.getContinuousLocationStream(
      distanceFilterMeters: 25,
    );

    if (stream != null && mounted) {
      _positionSubscription = stream.listen((Position pos) {
        if (!mounted) return;
        setState(() {
          _currentUserLocation = LatLng(pos.latitude, pos.longitude);
          _hasLiveGpsFix = true;
        });
      });
    }
  }

  Future<void> _centerOnUser({double zoom = 10.0}) async {
    setState(() => _isLocating = true);
    final Position? pos = await getCurrentLocation();
    if (!mounted) return;

    setState(() {
      _isLocating = false;
      if (pos != null) {
        _currentUserLocation = LatLng(pos.latitude, pos.longitude);
        _hasLiveGpsFix = true;
      }
    });

    _mapController.move(_currentUserLocation, zoom);

    if (pos == null && !_hasLiveGpsFix) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Showing default USM 10 KM zone (Allow browser GPS for live location).',
          ),
        ),
      );
    }
  }

  void _zoomBy(double delta) {
    final camera = _mapController.camera;
    final double nextZoom = (camera.zoom + delta).clamp(5.0, 18.5);
    _mapController.move(camera.center, nextZoom);
  }

  @override
  Widget build(BuildContext context) {
    final List<LatLng> geofenceRingPoints = _buildGeofenceCirclePoints(
      _currentUserLocation,
      ProximityAlertService.defaultAlertRadiusKm,
    );

    return Scaffold(
      body: StreamBuilder<QuerySnapshot>(
        stream: firestoreDb.collection('reports').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text("Error: ${snapshot.error}"));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final reports = snapshot.data!.docs;

          return Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _currentUserLocation,
                  initialZoom: 10.0,
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        "https://tile.openstreetmap.org/{z}/{x}/{y}.png",
                    userAgentPackageName: 'com.example.xrempit',
                  ),

                  // 1. Shaded 10 KM Geofence Fill
                  if (_showGeofenceRadius)
                    PolygonLayer(
                      polygons: [
                        Polygon(
                          points: geofenceRingPoints,
                          color: Colors.blue.withValues(alpha: 0.16),
                          borderColor: Colors.blue.shade800,
                          borderStrokeWidth: 3.0,
                        ),
                      ],
                    ),

                  // 2. Solid 10 KM Circular Boundary Ring
                  if (_showGeofenceRadius)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: geofenceRingPoints,
                          color: Colors.blue.shade800,
                          strokeWidth: 3.5,
                        ),
                      ],
                    ),

                  // 3. Reported Hotspots Marker Layer
                  MarkerLayer(
                    markers: reports
                        .map((doc) {
                          final data = doc.data() as Map<String, dynamic>;

                          if (data['Status'] != 'Pending') return null;
                          final time = data['Time'] as Timestamp?;
                          if (!ProximityAlertService.isWithin24Hours(time)) {
                            return null;
                          }

                          final geoPoint = data['GeoPoint'] as GeoPoint?;
                          if (geoPoint == null) return null;
                          if (geoPoint.latitude == 0 &&
                              geoPoint.longitude == 0) {
                            return null;
                          }

                          final point =
                              LatLng(geoPoint.latitude, geoPoint.longitude);
                          final isSelected = selectedReportId == doc.id;

                          return Marker(
                            width: 30,
                            height: 30,
                            point: point,
                            child: GestureDetector(
                              onTap: () async {
                                setState(() {
                                  selectedReportId = doc.id;
                                });

                                final double distKm = ProximityAlertService
                                    .calculateHaversineDistanceKm(
                                  _currentUserLocation,
                                  point,
                                );

                                await showDialog(
                                  context: context,
                                  builder: (_) => AlertDialog(
                                    title: Text(data['Type'] ?? "No Type"),
                                    content: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                            "Details: ${data['Details'] ?? ''}"),
                                        Text(
                                            "Location: ${data['Location'] ?? ''}"),
                                        Text(
                                          "Distance: ${distKm.toStringAsFixed(2)} KM away",
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: Colors.redAccent,
                                          ),
                                        ),
                                        Text(
                                          "Time: ${time != null ? time.toDate() : 'Just now'}",
                                        ),
                                      ],
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(context),
                                        child: const Text("Close"),
                                      ),
                                    ],
                                  ),
                                );

                                if (!mounted) return;
                                setState(() {
                                  selectedReportId = null;
                                });
                              },
                              child: TweenAnimationBuilder<double>(
                                tween: Tween<double>(
                                  begin: 1.0,
                                  end: isSelected ? 1.5 : 1.0,
                                ),
                                duration: const Duration(milliseconds: 300),
                                builder: (context, scale, child) {
                                  return Transform.scale(
                                    scale: scale,
                                    child: Container(
                                      width: 20,
                                      height: 20,
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.red.withValues(alpha: 0.8),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          );
                        })
                        .whereType<Marker>()
                        .toList(),
                  ),

                  // 4. Live User GPS Blue Dot Layer
                  MarkerLayer(
                    markers: [
                      Marker(
                        width: 28,
                        height: 28,
                        point: _currentUserLocation,
                        child: Tooltip(
                          message: _hasLiveGpsFix
                              ? 'Your Live GPS Location'
                              : 'Default Location (USM)',
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.blueAccent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: 3,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black26,
                                  blurRadius: 6,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              // Top-right 10 KM Geofence Toggle Chip
              Positioned(
                top: 12,
                right: 12,
                child: Material(
                  elevation: 3,
                  borderRadius: BorderRadius.circular(20),
                  color: Colors.white,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () {
                      setState(() {
                        _showGeofenceRadius = !_showGeofenceRadius;
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.radar,
                            size: 18,
                            color: _showGeofenceRadius
                                ? Colors.blueAccent
                                : Colors.grey,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _showGeofenceRadius
                                ? '10 KM Zone: ON'
                                : '10 KM Zone: OFF',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _showGeofenceRadius
                                  ? Colors.blueAccent
                                  : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Bottom-right Zoom +/- and Re-center Controls
              Positioned(
                bottom: 14,
                right: 14,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FloatingActionButton.small(
                      heroTag: 'zoom_in_btn',
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black87,
                      tooltip: 'Zoom In',
                      onPressed: () => _zoomBy(1.0),
                      child: const Icon(Icons.add),
                    ),
                    const SizedBox(height: 6),
                    FloatingActionButton.small(
                      heroTag: 'zoom_out_btn',
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black87,
                      tooltip: 'Zoom Out',
                      onPressed: () => _zoomBy(-1.0),
                      child: const Icon(Icons.remove),
                    ),
                    const SizedBox(height: 8),
                    FloatingActionButton.small(
                      heroTag: 'recenter_user_btn',
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.blueAccent,
                      tooltip: 'Center on My Location (10 KM View)',
                      onPressed: _isLocating ? null : () => _centerOnUser(),
                      child: _isLocating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
