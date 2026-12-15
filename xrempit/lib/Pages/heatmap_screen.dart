import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../Components/dev_user_switcher.dart';
import '../Components/hotspot_detail_sheet.dart';
import '../Components/map_tile_layer.dart';
import '../Components/proximity_alert_dialog.dart';
import '../Services/fetch_location_service.dart';
import '../Services/fetch_report_service.dart';
import '../Services/firestore_service.dart';
import '../Services/proximity_alert_service.dart';
import '../Theme/app_theme.dart';

bool shouldDisplayPublicMapMarker(
  Map<String, dynamic> data, {
  DateTime? now,
}) {
  final status = data['Status']?.toString() ?? '';
  if (!isPublicMapVisibleStatus(status)) return false;
  final geo = data['GeoPoint'];
  if (geo is! GeoPoint) return false;
  if (geo.latitude == 0 && geo.longitude == 0) return false;
  final rawTime = data['Time'];
  if (rawTime is Timestamp) {
    return !isReportOlderThan24Hours(rawTime.toDate(), now: now);
  }
  return true;
}

class HeatmapScreen extends StatefulWidget {
  final bool? enableSimulateGps;

  const HeatmapScreen({super.key, this.enableSimulateGps});

  @override
  State<HeatmapScreen> createState() => _HeatmapScreenState();
}

class _HeatmapScreenState extends State<HeatmapScreen> {
  static const LatLng _defaultCenter = LatLng(5.3542, 100.3008);

  final MapController _mapController = MapController();
  final ProximityAlertService _proximityService = ProximityAlertService();
  late final Stream<QuerySnapshot> _reportsStream;
  StreamSubscription<Position>? _positionSubscription;

  LatLng _currentUserLocation = _defaultCenter;
  bool _hasLiveGpsFix = false;
  bool _showGeofenceRadius = true;
  bool _isSimulationMode = false;
  bool _isLocating = true;
  bool _isAlertDialogOpen = false;
  String? selectedReportId;

  bool get _canSimulateGps =>
      kDebugMode &&
      (widget.enableSimulateGps ??
          DevUserSwitcherOverlay.isSimulateGpsEnabled(context));

  @override
  void initState() {
    super.initState();
    _reportsStream = firestoreDb
        .collection('reports')
        .where('Status', whereIn: const ['Pending', 'In Progress'])
        .snapshots();
    _initLiveLocationTracking();
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _mapController.dispose();
    super.dispose();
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
            _mapController.move(_currentUserLocation, 11.5);
          }
        });
      }
    }

    if (initialPos == null) return;

    final Stream<Position>? stream =
        await ProximityAlertService.getContinuousLocationStream(
      distanceFilterMeters: 25,
    );
    if (stream != null && mounted) {
      _positionSubscription = stream.listen(
        (Position pos) {
          if (!mounted || _isSimulationMode) return;
          setState(() {
            _currentUserLocation = LatLng(pos.latitude, pos.longitude);
            _hasLiveGpsFix = true;
          });
        },
        onError: (Object error) {
          debugPrint('GPS stream error: $error');
        },
      );
    }
  }

  Future<void> _centerOnUser({double zoom = 11.5}) async {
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
        SnackBar(
          content: Text(
            _canSimulateGps
                ? 'Showing default USM 10 KM zone (Tap Simulate GPS to test anywhere).'
                : 'Showing default USM 10 KM zone (enable GPS for live location).',
          ),
        ),
      );
    }
  }

  void _toggleSimulationMode() {
    if (!_canSimulateGps) return;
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
            'Simulation ON: Tap anywhere on the map to move your GPS location.',
          ),
        ),
      );
    } else {
      _centerOnUser();
    }
  }

  void _zoomBy(double delta) {
    final camera = _mapController.camera;
    _mapController.move(
      camera.center,
      (camera.zoom + delta).clamp(5.0, 18.5),
    );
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
      try {
        await ProximityAlertDialog.show(
          context: context,
          newlyEnteredHotspots: unalerted,
          onLocateNearest: () => _mapController.move(closest.coordinates, 14.5),
        );
      } finally {
        _isAlertDialogOpen = false;
      }
    });
  }

  Widget _buildLegendDot(Color color, String label, ThemeData theme) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return Scaffold(
      body: StreamBuilder<QuerySnapshot>(
        stream: _reportsStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error loading map: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final reports = snapshot.data?.docs ?? const [];
          final List<NearbyHotspot> nearbyHotspots =
              _proximityService.findHotspotsWithinRadius(
            userLocation: _currentUserLocation,
            reportDocs: reports,
          );
          _evaluateProximityAlerts(nearbyHotspots);

          final bool hasDanger = nearbyHotspots.isNotEmpty;
          final Color zoneBorderColor =
              hasDanger ? theme.colorScheme.primary : statusColors.radarAccent;
          final Color zoneFillColor = zoneBorderColor.withValues(alpha: 0.16);

          return Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _currentUserLocation,
                  initialZoom: 11.5,
                  onTap: (tapPosition, tappedPoint) {
                    if (!_canSimulateGps || !_isSimulationMode) return;
                    setState(() {
                      _proximityService.resetAlertHistory();
                      _currentUserLocation = tappedPoint;
                    });
                  },
                ),
                children: [
                  buildXRempitTileLayer(),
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
                  MarkerLayer(
                    markers: reports
                        .map((doc) {
                          final data = doc.data() as Map<String, dynamic>? ?? {};
                          if (!shouldDisplayPublicMapMarker(data)) return null;

                          final geo = data['GeoPoint'] as GeoPoint;
                          final point = LatLng(geo.latitude, geo.longitude);
                          final String status =
                              (data['Status'] ?? 'Pending').toString();
                          final String type =
                              (data['Type'] ?? 'Illegal Racing').toString();
                          final Color markerColor =
                              HotspotDetailSheet.colorForType(type);
                          final bool isSelected = selectedReportId == doc.id;
                          final Timestamp? time = data['Time'] as Timestamp?;
                          final String imageUrl = extractReportImageUrl(data);

                          return Marker(
                            width: 40,
                            height: 40,
                            point: point,
                            child: GestureDetector(
                              onTap: () async {
                                setState(() => selectedReportId = doc.id);
                                final double distKm = ProximityAlertService
                                    .calculateHaversineDistanceKm(
                                  _currentUserLocation,
                                  point,
                                );
                                await HotspotDetailSheet.show(
                                  context: context,
                                  reportId: (data['ID'] ?? doc.id).toString(),
                                  type: type,
                                  details: (data['Details'] ?? '').toString(),
                                  locationName: (data['Location']
                                              ?.toString()
                                              .trim()
                                              .isNotEmpty ==
                                          true)
                                      ? data['Location'].toString()
                                      : 'Pinned Hotspot',
                                  status: status,
                                  coordinates: point,
                                  distanceKm: distKm,
                                  timestamp: time,
                                  imageUrl: imageUrl,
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
                                      color: Colors.white,
                                      width: 2.0,
                                    ),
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
                              ? 'Simulated GPS (Tap map to move)'
                              : 'Your Location',
                          child: Container(
                            decoration: BoxDecoration(
                              color: _isSimulationMode
                                  ? statusColors.unresolved
                                  : statusColors.radarAccent,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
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
                      color: theme.colorScheme.surface,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => setState(
                          () => _showGeofenceRadius = !_showGeofenceRadius,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: statusColors.cardBorder),
                          ),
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
                                    ? zoneBorderColor
                                    : statusColors.mutedText,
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
                                      ? zoneBorderColor
                                      : statusColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_canSimulateGps) ...[
                      const SizedBox(height: 8),
                      Material(
                        elevation: 3,
                        borderRadius: BorderRadius.circular(20),
                        color: _isSimulationMode
                            ? statusColors.unresolved
                            : theme.colorScheme.surface,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: _toggleSimulationMode,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              border: _isSimulationMode
                                  ? null
                                  : Border.all(color: statusColors.cardBorder),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _isSimulationMode
                                        ? Colors.white24
                                        : theme.colorScheme.primary,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'DEV',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.touch_app,
                                  size: 16,
                                  color: _isSimulationMode
                                      ? Colors.white
                                      : theme.colorScheme.onSurface,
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
                                        : theme.colorScheme.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Positioned(
                bottom: 14,
                left: 12,
                child: Material(
                  elevation: 2,
                  borderRadius: BorderRadius.circular(14),
                  color: theme.colorScheme.surface.withValues(alpha: 0.94),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: statusColors.cardBorder),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        _buildLegendDot(
                          HotspotDetailSheet.colorForType('Illegal Racing'),
                          'Racing',
                          theme,
                        ),
                        _buildLegendDot(
                          HotspotDetailSheet.colorForType('Accident'),
                          'Accident',
                          theme,
                        ),
                        _buildLegendDot(
                          HotspotDetailSheet.colorForType('Gathering'),
                          'Gathering',
                          theme,
                        ),
                        _buildLegendDot(
                          HotspotDetailSheet.colorForType('Other'),
                          'Other',
                          theme,
                        ),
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
                      backgroundColor: theme.colorScheme.surface,
                      foregroundColor: theme.colorScheme.onSurface,
                      onPressed: () => _zoomBy(1.0),
                      child: const Icon(Icons.add),
                    ),
                    const SizedBox(height: 6),
                    FloatingActionButton.small(
                      heroTag: 'zoom_out_btn',
                      backgroundColor: theme.colorScheme.surface,
                      foregroundColor: theme.colorScheme.onSurface,
                      onPressed: () => _zoomBy(-1.0),
                      child: const Icon(Icons.remove),
                    ),
                    const SizedBox(height: 8),
                    FloatingActionButton.small(
                      heroTag: 'recenter_user_btn',
                      backgroundColor: theme.colorScheme.surface,
                      foregroundColor: statusColors.radarAccent,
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
