// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../Components/hotspot_detail_sheet.dart';
import '../Components/proximity_alert_dialog.dart';
import '../Services/fetch_location_service.dart';
import '../Services/firestore_service.dart';
import '../Services/proximity_alert_service.dart';
import '../Components/map_tile_layer.dart';
import '../Components/report_image_preview.dart';
import '../Components/status_pill.dart';
import '../Services/fetch_report_service.dart';
import '../Services/firestore_service.dart';
import '../Theme/app_theme.dart';

bool shouldDisplayPublicMapMarker(
  Map<String, dynamic> data, {
  DateTime? now,
}) {
  final status = data['Status']?.toString()ge_preview.dart';
import '../Components/status_pill.dart';
import '../Services/fetch_report_service.dart';
import '../Services/firestore_service.dart';
import '../Theme/app_theme.dart'; ?? '';
  if (!isPublicMapVisibleStatus(status)) return false;
  if (data['GeoPoint'] is! GeoPoint) return false;
  final rawTime = data['Time'];
  if (rawTime is Timestamp) {
    return !isReportOlderThan24Hours(rawTime.toDate(), now: now);
  }
  return true;
}

class HeatmapScreen extends StatefulWidget {
  const HeatmapScreen({super.key});

  @override
  State<HeatmapScreen> createState() => _HeatmapScreenState();
}

class _HeatmapScreenState extends State<HeatmapScreen> {
  static const LatLng _defaultCenter = LatLng(5.3542, 100.3008); // USM Penang

  final MapController _mapController = MapController();
  final ProximityAlertService _proximityService = ProximityAlertService();
  StreamSubscription<Position>? _positionSubscription;

  LatLng _currentUserLocation = _defaultCenter;
  bool _hasLiveGpsFix = false;
  bool _showGeofenceRadius = true;
  bool _isSimulationMode = false;
  bool _isLocating = true;
  bool _isAlertDialogOpen = false;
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

  List<LatLng> _buildGeofencePolygonPoints(
    LatLng center,
    double radiusKm, {
    int points = 72,
  }) {
    const double earthRadiusKm = 6371.0;
    final double latRad = center.latitude * (math.pi / 180.0);
    final double lonRad = center.longitude * (math.pi / 180.0);
    final double angularDistance = radiusKm / earthRadiusKm;

    final List<LatLng> ring = [];
    for (int i = 0; i < points; i++) {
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
      ring.add(LatLng(
        pointLatRad * (180.0 / math.pi),
        pointLonRad * (180.0 / math.pi),
      ));
    }
    return ring;
  }

  Future<void> _initLiveLocationTracking() async {
    final Position? initialPos = await getCurrentLocation();
    if (mounted) {
      setState(() {
        if (initialPos != null && !_isSimulationMode) {
          _currentUserLocation =
              LatLng(initialPos.latitude, initialPos.longitude);
          _hasLiveGpsFix = true;
        }
        _isLocating = false;
      });
      if (initialPos != null && !_isSimulationMode) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _mapController.move(_currentUserLocation, 9.8);
          }
        });
      }
    }

    final Stream<Position>? stream =
        await ProximityAlertService.getContinuousLocationStream(
      distanceFilterMeters: 25,
    );
    if (stream != null && mounted) {
      _positionSubscription = stream.listen((Position pos) {
        if (!mounted || _isSimulationMode) return;
        setState(() {
          _currentUserLocation = LatLng(pos.latitude, pos.longitude);
          _hasLiveGpsFix = true;
        });
      });
    }
  }

  Future<void> _centerOnUser({double zoom = 9.8}) async {
    if (_isSimulationMode) {
      _mapController.move(_currentUserLocation, zoom);
      return;
    }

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
              'Showing default USM 10 KM zone (Tap Simulate GPS to test anywhere).'),
        ),
      );
    }
  }

  void _toggleSimulationMode() {
    setState(() {
      _isSimulationMode = !_isSimulationMode;
      _proximityService.resetAlertHistory();
    });

    ScaffoldMessenger.of(context).clearSnackBars();
    if (_isSimulationMode) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 3),
          content: Text(
              'Simulation ON: Tap anywhere on the map to move your driver GPS!'),
        ),
      );
    } else {
      _centerOnUser();
    }
  }

  void _zoomBy(double delta) {
    final camera = _mapController.camera;
    _mapController.move(camera.center, (camera.zoom + delta).clamp(5.0, 18.5));
  }

  void _evaluateProximityAlerts(List<NearbyHotspot> nearbyHotspots) {
    if (_isAlertDialogOpen || nearbyHotspots.isEmpty) return;

    final List<NearbyHotspot> unalerted =
        _proximityService.extractUnalertedHotspots(nearbyHotspots);
    if (unalerted.isEmpty) return;

    _isAlertDialogOpen = true;
    final NearbyHotspot closest = unalerted.first;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _isAlertDialogOpen = false;
        return;
      }
      await ProximityAlertDialog.show(
        context: context,
        newlyEnteredHotspots: unalerted,
        onLocateNearest: () => _mapController.move(closest.coordinates, 14.5),
      );
      _isAlertDialogOpen = false;
    });
  }

  Widget _buildLegendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label,
            style:
                const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<LatLng> polygonPoints = _buildGeofencePolygonPoints(
      _currentUserLocation,
      ProximityAlertService.defaultAlertRadiusKm,
    );
    final List<LatLng> closedRingPoints = [
      ...polygonPoints,
      polygonPoints.first,
    ];
  String? selectedReportId;

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);

    return Scaffold(
      body: StreamBuilder<QuerySnapshot>(
        stream: firestoreDb
            .collection('reports')
            .where('Status', whereIn: const ['Pending', 'In Progress'])
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error loading map: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final reports = snapshot.data!.docs;
          final List<NearbyHotspot> nearbyHotspots =
              _proximityService.findHotspotsWithinRadius(
            userLocation: _currentUserLocation,
            reportDocs: reports,
          );
          _evaluateProximityAlerts(nearbyHotspots);

          final bool hasDanger = nearbyHotspots.isNotEmpty;
          final Color zoneFillColor = hasDanger
              ? Colors.redAccent.withValues(alpha: 0.22)
              : Colors.blueAccent.withValues(alpha: 0.22);
          final Color zoneBorderColor =
              hasDanger ? Colors.red.shade700 : Colors.blue.shade700;

          return Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _currentUserLocation,
                  initialZoom: 9.8,
                  onTap: (tapPosition, tappedPoint) {
                    if (!_isSimulationMode) return;
                    setState(() {
                      _proximityService.resetAlertHistory();
                      _currentUserLocation = tappedPoint;
                    });
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        "https://tile.openstreetmap.org/{z}/{x}/{y}.png",
                    userAgentPackageName: 'com.example.xrempit',
                  ),
                  if (_showGeofenceRadius)
                    PolygonLayer(
                      polygons: [
                        Polygon(
                          points: polygonPoints,
                          color: zoneFillColor,
                          borderColor: zoneBorderColor,
                          borderStrokeWidth: 2.5,
                        ),
                      ],
                    ),
                  if (_showGeofenceRadius)
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: _currentUserLocation,
                          radius: 10000,
                          useRadiusInMeter: true,
                          color: zoneFillColor,
                          borderColor: zoneBorderColor,
                          borderStrokeWidth: 2.5,
                        ),
                      ],
                    ),
                  if (_showGeofenceRadius)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: closedRingPoints,
                          color: zoneBorderColor,
                          strokeWidth: 3.0,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: reports
                        .map((doc) {
                          final data = doc.data() as Map<String, dynamic>;
                          final String status =
                              (data['Status'] ?? 'Pending').toString();
                          if (status == 'Solved' || status == 'Resolved') {
                            return null;
                          }
                          final Timestamp? time = data['Time'] as Timestamp?;
                          if (!ProximityAlertService.isWithin24Hours(time)) {
                            return null;
                          }
                          final GeoPoint? geo = data['GeoPoint'] as GeoPoint?;
                          if (geo == null ||
                              (geo.latitude == 0 && geo.longitude == 0)) {
                            return null;
                          }

                          final LatLng point =
                              LatLng(geo.latitude, geo.longitude);
                          final String type =
                              (data['Type'] ?? 'Illegal Racing').toString();
                          final Color markerColor =
                              HotspotDetailSheet.colorForType(type);
                          final bool isSelected = selectedReportId == doc.id;

                          return Marker(
                            width: 40,
                            height: 40,
                            point: point,
                            child: GestureDetector(
                              onTap: () async {
                                setState(() => selectedReportId = doc.id);
                                final double distKm = ProximityAlertService
                                    .calculateHaversineDistanceKm(
                                        _currentUserLocation, point);
                                await HotspotDetailSheet.show(
                                  context: context,
                                  reportId: (data['ID'] ?? doc.id).toString(),
                                  type: type,
                                  details: (data['Details'] ?? '').toString(),
                                  locationName:
                                      (data['Location'] ?? 'Pinned Hotspot')
                                          .toString(),
                                  status: status,
                                  coordinates: point,
                                  distanceKm: distKm,
                                  timestamp: time,
                                );
                                if (!mounted) return;
                                setState(() => selectedReportId = null);
                              },
                              child: Transform.scale(
                                scale: isSelected ? 1.3 : 1.0,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: markerColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: Colors.white, width: 2.0),
                                    boxShadow: [
                                      BoxShadow(
                                        color:
                                            markerColor.withValues(alpha: 0.45),
                                        blurRadius: 8,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    HotspotDetailSheet.iconForType(type),
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          );
                        })
                        .whereType<Marker>()
                        .toList(),
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        width: 28,
                        height: 28,
                        point: _currentUserLocation,
                        child: Tooltip(
                          message: _isSimulationMode
                              ? 'Simulated Driver GPS (Tap map to move)'
                              : 'Your Driver Location',
                          child: Container(
                            decoration: BoxDecoration(
                              color: _isSimulationMode
                                  ? Colors.deepOrange
                                  : Colors.blueAccent,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: const [
                                BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 6,
                                    spreadRadius: 1),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Positioned(
                top: 12,
                left: 12,
                right: 156,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ProximityStatusBanner(
                    nearbyHotspots: nearbyHotspots,
                    onTapNearest: nearbyHotspots.isNotEmpty
                        ? () => _mapController.move(
                              nearbyHotspots.first.coordinates,
                              14.5,
                            )
                        : null,
                  ),
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Material(
                      elevation: 3,
                      borderRadius: BorderRadius.circular(20),
                      color: Colors.white,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => setState(
                            () => _showGeofenceRadius = !_showGeofenceRadius),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.radar,
                                  size: 18,
                                  color: _showGeofenceRadius
                                      ? zoneBorderColor
                                      : Colors.grey),
                              const SizedBox(width: 6),
                              Text(
                                _showGeofenceRadius
                                    ? '10 KM Zone: ON'
                                    : '10 KM Zone: OFF',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _showGeofenceRadius
                                      ? zoneBorderColor
                                      : Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Material(
                      elevation: 3,
                      borderRadius: BorderRadius.circular(20),
                      color:
                          _isSimulationMode ? Colors.deepOrange : Colors.white,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: _toggleSimulationMode,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.touch_app,
                                size: 16,
                                color: _isSimulationMode
                                    ? Colors.white
                                    : Colors.black87,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _isSimulationMode
                                    ? 'Simulating (Tap Map)'
                                    : 'Simulate GPS',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: _isSimulationMode
                                      ? Colors.white
                                      : Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                bottom: 14,
                left: 12,
                child: Material(
                  elevation: 2,
                  borderRadius: BorderRadius.circular(14),
                  color: Colors.white.withValues(alpha: 0.94),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        _buildLegendDot(Colors.red.shade900, 'SOS'),
                        _buildLegendDot(Colors.redAccent.shade700, 'Racing'),
                        _buildLegendDot(Colors.deepOrange.shade700, 'Accident'),
                        _buildLegendDot(Colors.amber.shade800, 'Gathering'),
                      ],
                    ),
                  ),
                ),
              ),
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
                      onPressed: () => _zoomBy(1.0),
                      child: const Icon(Icons.add),
                    ),
                    const SizedBox(height: 6),
                    FloatingActionButton.small(
                      heroTag: 'zoom_out_btn',
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black87,
                      onPressed: () => _zoomBy(-1.0),
                      child: const Icon(Icons.remove),
                    ),
                    const SizedBox(height: 8),
                    FloatingActionButton.small(
                      heroTag: 'recenter_user_btn',
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.blueAccent,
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
          final reports = snapshot.data?.docs ?? [];

          return FlutterMap(
            options: const MapOptions(
              initialCenter: LatLng(5.3542, 100.3008),
              initialZoom: 15.5,
            ),
            children: [
              buildXRempitTileLayer(),
              MarkerLayer(
                markers: reports
                    .map((doc) {
                      final data = doc.data() as Map<String, dynamic>? ?? {};
                      if (!shouldDisplayPublicMapMarker(data)) return null;

                      final geoPoint = data['GeoPoint'] as GeoPoint;

                      final point = LatLng(
                        geoPoint.latitude,
                        geoPoint.longitude,
                      );
                      final isSelected = selectedReportId == doc.id;
                      final time = data['Time'] as Timestamp?;
                      final type = data['Type']?.toString() ?? 'Report';
                      final status = data['Status']?.toString() ?? 'Pending';
                      final imageUrl = extractReportImageUrl(data);
                      final pinColor = statusColors.colorForStatus(
                        status,
                        type: type,
                      );

                      return Marker(
                        width: 34,
                        height: 34,
                        point: point,
                        child: GestureDetector(
                          onTap: () async {
                            setState(() => selectedReportId = doc.id);

                            final formattedTime = time != null
                                ? DateFormat('dd MMM yyyy, HH:mm')
                                    .format(time.toDate())
                                : 'Unknown';

                            await showDialog(
                              context: context,
                              builder: (_) => AlertDialog(
                                title: Row(
                                  children: [
                                    Expanded(child: Text(type)),
                                    StatusPill(status: status, type: type),
                                  ],
                                ),
                                content: SizedBox(
                                  width: 320,
                                  child: SingleChildScrollView(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (imageUrl.isNotEmpty) ...[
                                          ReportImagePreview(
                                            url: imageUrl,
                                            height: 160,
                                          ),
                                          const SizedBox(height: 12),
                                        ],
                                        Text(
                                          'Details: ${data['Details']?.toString().trim().isNotEmpty == true ? data['Details'] : 'No description provided'}',
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Location: ${data['Location']?.toString().trim().isNotEmpty == true ? data['Location'] : 'GPS pin recorded'}',
                                        ),
                                        const SizedBox(height: 6),
                                        Text('Reported: $formattedTime'),
                                      ],
                                    ),
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Close'),
                                  ),
                                ],
                              ),
                            );

                            if (!mounted) return;
                            setState(() => selectedReportId = null);
                          },
                          child: TweenAnimationBuilder<double>(
                            tween: Tween<double>(
                              begin: 1.0,
                              end: isSelected ? 1.35 : 1.0,
                            ),
                            duration: const Duration(milliseconds: 220),
                            builder: (context, scale, child) {
                              return Transform.scale(
                                scale: scale,
                                child: Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: pinColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2.5,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black38,
                                        blurRadius: 6,
                                        offset: Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.two_wheeler,
                                    size: 13,
                                    color: Colors.white,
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
            ],
          );
        },
      ),
    );
  }
}
