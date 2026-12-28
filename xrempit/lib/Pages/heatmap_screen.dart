import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../Components/dev_user_switcher.dart';
import '../Components/hotspot_detail_sheet.dart';
import '../Components/launch_splash_gate.dart';
import '../Components/map_legend_drawer.dart';
import '../Components/map_overlay_layer.dart';
import '../Components/map_tile_layer.dart';
import '../Components/proximity_alert_dialog.dart';
import '../Models/police_station.dart';
import '../Services/alert_sound_native.dart'
    if (dart.library.js_interop) '../Services/alert_sound_web.dart';
import '../Services/fetch_location_service.dart';
import '../Services/fetch_report_service.dart';
import '../Services/firestore_service.dart';
import '../Services/police_action_service.dart';
import '../Services/proximity_alert_service.dart';
import '../Services/route_suggestion_service.dart';
import '../Theme/app_theme.dart';

const Color kPoliceDispatchRouteColor = Color(0xFFDC2626);
const Color kCivilianStationRouteColor = Color(0xFF16A34A);

bool isValidMapLatLng(double lat, double lng) {
  if (!lat.isFinite || !lng.isFinite) return false;
  if (lat == 0 && lng == 0) return false;
  return lat >= -80.0 && lat <= 80.0 && lng >= -180.0 && lng <= 180.0;
}

bool shouldDisplayPublicMapMarker(
  Map<String, dynamic> data, {
  DateTime? now,
}) {
  final status = data['Status']?.toString() ?? '';
  if (!isPublicMapVisibleStatus(status)) return false;
  final geo = data['GeoPoint'];
  if (geo is! GeoPoint) return false;
  if (!isValidMapLatLng(geo.latitude, geo.longitude)) return false;
  final rawTime = data['Time'];
  if (rawTime is Timestamp) {
    return !isReportOlderThan24Hours(rawTime.toDate(), now: now);
  }
  return true;
}

bool shouldDisplayPoliceAssignedMapMarker(Map<String, dynamic> data) {
  final status = data['Status']?.toString() ?? '';
  if (!isPublicMapVisibleStatus(status)) return false;
  final geo = data['GeoPoint'];
  if (geo is! GeoPoint) return false;
  return isValidMapLatLng(geo.latitude, geo.longitude);
}

List<({String docId, Map<String, dynamic> data})> filterPoliceMapEntries(
  Iterable<({String docId, Map<String, dynamic> data})> entries, {
  String? prioritizedDocId,
}) {
  final active = entries
      .where((entry) => shouldDisplayPoliceAssignedMapMarker(entry.data))
      .toList();
  final cleanPriority = prioritizedDocId?.trim() ?? '';
  if (cleanPriority.isNotEmpty) {
    for (final entry in active) {
      if (entry.docId == cleanPriority) {
        return [entry];
      }
    }
  }
  return active;
}

double calculateBearingDegrees(LatLng from, LatLng to) {
  if (from == to) return 0.0;
  final lat1 = from.latitudeInRad;
  final lat2 = to.latitudeInRad;
  final dLon = (to.longitude - from.longitude) * math.pi / 180.0;
  final y = math.sin(dLon) * math.cos(lat2);
  final x = math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
  final brng = math.atan2(y, x) * 180.0 / math.pi;
  return (brng + 360.0) % 360.0;
}

({String docId, Map<String, dynamic> data})? pickAutoRoutedReportMapEntry(
  Iterable<({String docId, Map<String, dynamic> data})> entries, {
  DateTime? now,
}) {
  ({String docId, Map<String, dynamic> data})? newest;
  DateTime? newestTime;

  for (final entry in entries) {
    if (!shouldDisplayPublicMapMarker(entry.data, now: now)) continue;
    final rawTime = entry.data['Time'];
    final candidateTime = rawTime is Timestamp
        ? rawTime.toDate()
        : DateTime.fromMillisecondsSinceEpoch(0);
    if (newest == null ||
        newestTime == null ||
        candidateTime.isAfter(newestTime)) {
      newest = entry;
      newestTime = candidateTime;
    }
  }
  return newest;
}

class PoliceStationMapMarker extends StatelessWidget {
  final PoliceStation station;
  final bool isHighlighted;
  final Color highlightColor;
  final VoidCallback? onTap;

  const PoliceStationMapMarker({
    super.key,
    required this.station,
    this.isHighlighted = false,
    this.highlightColor = kPoliceDispatchRouteColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const stationNavy = Color(0xFF1E3A8A);
    final borderAccent = highlightColor == kCivilianStationRouteColor
        ? const Color(0xFF4ADE80)
        : const Color(0xFFFACC15);

    return Tooltip(
      message: '${station.name} · ${station.assignedOfficerName}',
      child: GestureDetector(
        onTap: onTap,
        child: Transform.scale(
          scale: isHighlighted ? 1.15 : 1.0,
          child: Container(
            decoration: BoxDecoration(
              color: stationNavy,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isHighlighted ? borderAccent : Colors.white,
                width: isHighlighted ? 2.5 : 2.0,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                Icons.local_police,
                size: 19,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class WazeNavigationMarker extends StatelessWidget {
  final double headingDegrees;
  final bool isSimulated;

  const WazeNavigationMarker({
    super.key,
    this.headingDegrees = 0.0,
    this.isSimulated = false,
  });

  @override
  Widget build(BuildContext context) {
    final puckColor =
        isSimulated ? const Color(0xFFF59E0B) : const Color(0xFF00B4D8);
    final safeHeading = headingDegrees.isFinite ? headingDegrees : 0.0;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: puckColor.withValues(alpha: 0.45),
            blurRadius: 10,
            spreadRadius: 2,
          ),
          const BoxShadow(
            color: Colors.black26,
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(3),
      child: Container(
        decoration: BoxDecoration(
          color: puckColor,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Transform.rotate(
            angle: safeHeading * math.pi / 180.0,
            child: const Icon(
              Icons.navigation_rounded,
              size: 19,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showPoliceStationDetailSheet(
  BuildContext context,
  PoliceStation station,
) {
  return showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) {
      final sheetTheme = Theme.of(sheetContext);
      final statusColors = XRempitStatusColors.of(sheetContext);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: statusColors.cardBorder,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E3A8A),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.local_police,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PENANG POLICE STATION',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: sheetTheme.colorScheme.secondary,
                            letterSpacing: 0.5,
                          ),
                        ),
                        Text(
                          station.name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          station.district,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: statusColors.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: statusColors.inputFill,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: statusColors.cardBorder),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.badge_outlined,
                      color: sheetTheme.colorScheme.secondary,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Assigned Officer on Duty',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: statusColors.mutedText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${station.assignedOfficerName} · ${station.assignedOfficerBadge}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final uri = Uri.parse(
                      'https://www.google.com/maps/search/?api=1&query='
                      '${station.coordinates.latitude},${station.coordinates.longitude}',
                    );
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  },
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Open Station in Google Maps'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class HeatmapScreen extends StatefulWidget {
  final bool? enableSimulateGps;
  final bool isPoliceView;
  final RouteSuggestionService? routeService;
  final List<({String docId, Map<String, dynamic> data})>? debugReportEntries;
  final String? debugPrioritizedReportId;
  final Future<void> Function()? onClearPrioritizedReport;

  const HeatmapScreen({
    super.key,
    this.enableSimulateGps,
    this.isPoliceView = false,
    this.routeService,
    this.debugReportEntries,
    this.debugPrioritizedReportId,
    this.onClearPrioritizedReport,
  });

  @override
  State<HeatmapScreen> createState() => _HeatmapScreenState();
}

class _HeatmapScreenState extends State<HeatmapScreen>
    with WidgetsBindingObserver {
  static const LatLng _defaultCenter = LatLng(5.3542, 100.3008);

  final MapController _mapController = MapController();
  final ProximityAlertService _proximityService = ProximityAlertService();
  late RouteSuggestionService _routeService;
  Stream<QuerySnapshot>? _reportsStream;
  StreamSubscription<String?>? _prioritySubscription;
  StreamSubscription<Position>? _positionSubscription;
  String _officerUid = '';
  String? _prioritizedReportId;

  LatLng _currentUserLocation = _defaultCenter;
  double _userHeadingDegrees = 0.0;
  bool _hasLiveGpsFix = false;
  bool _showGeofenceRadius = true;
  bool _isSimulationMode = false;
  bool _isLocating = true;
  bool _isAlertDialogOpen = false;
  bool _isAppInForeground = true;
  String? selectedReportId;

  String? _lastAutoRoutedNewestDocId;
  String? _routedDocId;
  String _routedReportLabel = '';
  LatLng? _routedDestination;
  SuggestedDispatchRoute? _activeSuggestedRoute;
  SuggestedDispatchRoute? _officerToCaseRoute;
  int _officerRouteReqId = 0;

  SuggestedDispatchRoute? _civilianStationRoute;
  int _civilianRouteReqId = 0;
  LatLng? _lastCivilianRouteOrigin;
  QuerySnapshot? _lastReportsSnapshot;
  List<({String docId, Map<String, dynamic> data})> _cachedReportEntries =
      const [];
  bool _listeningForSplash = false;

  bool get _canSimulateGps =>
      widget.enableSimulateGps ??
      DevUserSwitcherOverlay.isSimulateGpsEnabled(context);

  void _configureStreams() {
    _prioritySubscription?.cancel();
    _prioritySubscription = null;
    if (widget.debugReportEntries != null) {
      _prioritizedReportId = widget.debugPrioritizedReportId?.trim();
      _isLocating = false;
      return;
    }

    if (widget.isPoliceView) {
      String uid = '';
      try {
        uid = FirebaseAuth.instance.currentUser?.uid.trim() ?? '';
      } catch (_) {
        uid = '';
      }
      _officerUid = uid;
      _reportsStream = uid.isEmpty
          ? null
          : firestoreDb
              .collection('reports')
              .where('assignedOfficerUid', isEqualTo: uid)
              .limit(60)
              .snapshots();
      if (uid.isNotEmpty) {
        _prioritySubscription =
            watchOfficerPrioritizedReportId(uid).listen((docId) {
          if (!mounted) return;
          setState(() => _prioritizedReportId = docId);
        });
      }
    } else {
      _officerUid = '';
      _prioritizedReportId = null;
      _reportsStream = firestoreDb
          .collection('reports')
          .where('Status', whereIn: const ['Pending', 'In Progress'])
          .limit(60)
          .snapshots();
    }
  }

  Future<void> _clearPrioritizedCase() async {
    if (widget.onClearPrioritizedReport != null) {
      await widget.onClearPrioritizedReport!();
    } else if (_officerUid.isNotEmpty) {
      await setOfficerPrioritizedReport(
        officerUid: _officerUid,
        reportDocId: null,
      );
    }
    if (!mounted) return;
    setState(() {
      _prioritizedReportId = null;
      _lastAutoRoutedNewestDocId = null;
      _routedDocId = null;
      _routedDestination = null;
      _activeSuggestedRoute = null;
      _officerToCaseRoute = null;
    });
  }

  void _handleSplashComplete() {
    if (LaunchSplashGate.isComplete.value && mounted) {
      LaunchSplashGate.isComplete.removeListener(_handleSplashComplete);
      _listeningForSplash = false;
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _routeService = widget.routeService ?? RouteSuggestionService();
    if (!LaunchSplashGate.isComplete.value) {
      _listeningForSplash = true;
      LaunchSplashGate.isComplete.addListener(_handleSplashComplete);
    }
    if (!widget.isPoliceView) {
      _seedImmediateCivilianRoute(_currentUserLocation);
      unawaited(_refreshCivilianRoute(_currentUserLocation));
    }
    _configureStreams();
    if (widget.debugReportEntries == null) {
      _initLiveLocationTracking();
    }
  }

  @override
  void didUpdateWidget(covariant HeatmapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.routeService != oldWidget.routeService) {
      _routeService = widget.routeService ?? RouteSuggestionService();
    }
    if (widget.debugPrioritizedReportId != oldWidget.debugPrioritizedReportId &&
        widget.debugReportEntries != null) {
      _prioritizedReportId = widget.debugPrioritizedReportId?.trim();
    }
    if (widget.isPoliceView != oldWidget.isPoliceView ||
        widget.debugReportEntries != oldWidget.debugReportEntries) {
      _configureStreams();
      if (widget.isPoliceView) {
        _civilianStationRoute = null;
        _lastAutoRoutedNewestDocId = null;
      } else {
        _routedDocId = null;
        _routedDestination = null;
        _activeSuggestedRoute = null;
        _officerToCaseRoute = null;
        _seedImmediateCivilianRoute(_currentUserLocation);
        unawaited(_refreshCivilianRoute(_currentUserLocation));
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppInForeground = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_listeningForSplash) {
      LaunchSplashGate.isComplete.removeListener(_handleSplashComplete);
    }
    _prioritySubscription?.cancel();
    _positionSubscription?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _initLiveLocationTracking() async {
    final Position? initialPos = await getCurrentLocation();
    final bool hasValidInitialPos = initialPos != null &&
        isValidMapLatLng(initialPos.latitude, initialPos.longitude);
    if (mounted) {
      setState(() {
        if (hasValidInitialPos && !_isSimulationMode) {
          _currentUserLocation =
              LatLng(initialPos.latitude, initialPos.longitude);
          if (initialPos.heading.isFinite && initialPos.heading >= 0) {
            _userHeadingDegrees = initialPos.heading;
          }
          _hasLiveGpsFix = true;
        }
        _isLocating = false;
      });
      if (hasValidInitialPos && !_isSimulationMode) {
        if (!widget.isPoliceView) {
          unawaited(_refreshCivilianRoute(_currentUserLocation));
        } else if (_routedDestination != null && _routedDocId != null) {
          unawaited(
            _refreshOfficerToCaseRoute(
              officerLocation: _currentUserLocation,
              destination: _routedDestination!,
              docId: _routedDocId!,
            ),
          );
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _mapController.move(_currentUserLocation, 11.5);
          }
        });
      }
    }

    if (!hasValidInitialPos) return;

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      unawaited(requestAlertNotificationPermission());
    }

    final Stream<Position>? stream =
        await ProximityAlertService.getContinuousLocationStream(
      distanceFilterMeters: kIsWeb ? 100 : 35,
    );
    if (stream != null && mounted) {
      _positionSubscription = stream.listen(
        (Position pos) {
          if (!mounted ||
              _isSimulationMode ||
              !isValidMapLatLng(pos.latitude, pos.longitude)) {
            return;
          }
          final nextPoint = LatLng(pos.latitude, pos.longitude);
          setState(() {
            if (pos.heading.isFinite && pos.heading > 0) {
              _userHeadingDegrees = pos.heading;
            } else if (nextPoint != _currentUserLocation) {
              _userHeadingDegrees =
                  calculateBearingDegrees(_currentUserLocation, nextPoint);
            }
            _currentUserLocation = nextPoint;
            _hasLiveGpsFix = true;
          });
          if (!_isAppInForeground) {
            final entries = widget.isPoliceView
                ? filterPoliceMapEntries(
                    _cachedReportEntries,
                    prioritizedDocId: _prioritizedReportId,
                  )
                : _cachedReportEntries;
            final nearby = _proximityService.findHotspotsFromEntries(
              userLocation: nextPoint,
              entries: entries,
            );
            _evaluateProximityAlerts(nearby);
          }
          if (!widget.isPoliceView) {
            unawaited(_refreshCivilianRoute(_currentUserLocation));
          } else if (_routedDestination != null && _routedDocId != null) {
            unawaited(
              _refreshOfficerToCaseRoute(
                officerLocation: _currentUserLocation,
                destination: _routedDestination!,
                docId: _routedDocId!,
              ),
            );
          }
        },
        onError: (Object error) {
          debugPrint('GPS stream error: $error');
        },
      );
    }
  }

  Future<void> _centerOnUser({double zoom = 11.5}) async {
    _mapController.move(_currentUserLocation, zoom);
    if (_isSimulationMode || _isLocating) {
      return;
    }

    if (_hasLiveGpsFix && _positionSubscription != null) {
      return;
    }

    setState(() => _isLocating = true);
    final Position? pos = await getCurrentLocation();
    if (!mounted) return;

    final bool gotValidPos =
        pos != null && isValidMapLatLng(pos.latitude, pos.longitude);
    setState(() {
      _isLocating = false;
      if (gotValidPos) {
        _currentUserLocation = LatLng(pos.latitude, pos.longitude);
        if (pos.heading.isFinite && pos.heading > 0) {
          _userHeadingDegrees = pos.heading;
        }
        _hasLiveGpsFix = true;
      }
    });

    if (gotValidPos) {
      _mapController.move(_currentUserLocation, zoom);
      if (!widget.isPoliceView) {
        unawaited(_refreshCivilianRoute(_currentUserLocation));
      } else if (_routedDestination != null && _routedDocId != null) {
        unawaited(
          _refreshOfficerToCaseRoute(
            officerLocation: _currentUserLocation,
            destination: _routedDestination!,
            docId: _routedDocId!,
          ),
        );
      }
    } else if (!_hasLiveGpsFix) {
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
      _currentUserLocation,
      (camera.zoom + delta).clamp(kXRempitMinZoom, kXRempitMaxZoom),
    );
  }

  void _seedImmediateCivilianRoute(LatLng origin) {
    if (!isValidMapLatLng(origin.latitude, origin.longitude)) return;
    final station = findNearestPoliceStation(origin);
    final approxKm = ProximityAlertService.calculateHaversineDistanceKm(
      origin,
      station.coordinates,
    );
    _civilianStationRoute = SuggestedDispatchRoute(
      station: station,
      points: [origin, station.coordinates],
      distanceKm: approxKm,
      etaMinutes: math.max(1, ((approxKm / 45.0) * 60.0).ceil()),
      isFallbackDirectLine: true,
    );
  }

  Future<void> _refreshCivilianRoute(LatLng origin) async {
    if (widget.isPoliceView ||
        !isValidMapLatLng(origin.latitude, origin.longitude)) {
      return;
    }
    if (_lastCivilianRouteOrigin != null &&
        _civilianStationRoute != null &&
        !_civilianStationRoute!.isFallbackDirectLine) {
      final movedKm = ProximityAlertService.calculateHaversineDistanceKm(
        _lastCivilianRouteOrigin!,
        origin,
      );
      if (movedKm < 0.2) return;
    }
    _lastCivilianRouteOrigin = origin;
    final reqId = ++_civilianRouteReqId;
    if (mounted) {
      setState(() => _seedImmediateCivilianRoute(origin));
    }
    final resolved = await _routeService.getCivilianRouteToNearestStation(
      origin,
    );
    if (!mounted || widget.isPoliceView || reqId != _civilianRouteReqId) return;
    setState(() {
      _civilianStationRoute = resolved;
    });
  }

  Future<void> _refreshOfficerToCaseRoute({
    required LatLng officerLocation,
    required LatLng destination,
    required String docId,
  }) async {
    if (!widget.isPoliceView ||
        !isValidMapLatLng(officerLocation.latitude, officerLocation.longitude) ||
        !isValidMapLatLng(destination.latitude, destination.longitude)) {
      return;
    }
    final reqId = ++_officerRouteReqId;
    final station = findNearestPoliceStation(destination);
    final approxOfficerKm = ProximityAlertService.calculateHaversineDistanceKm(
      officerLocation,
      destination,
    );
    if (mounted && _routedDocId == docId) {
      setState(() {
        _officerToCaseRoute = SuggestedDispatchRoute(
          station: station,
          points: [officerLocation, destination],
          distanceKm: approxOfficerKm,
          etaMinutes: math.max(1, ((approxOfficerKm / 45.0) * 60.0).ceil()),
          isFallbackDirectLine: true,
        );
      });
    }

    final resolvedOfficerRoute = await _routeService.getOfficerRouteToCase(
      officerLocation: officerLocation,
      caseLocation: destination,
    );
    if (!mounted ||
        !widget.isPoliceView ||
        _routedDocId != docId ||
        reqId != _officerRouteReqId) {
      return;
    }
    setState(() {
      _officerToCaseRoute = resolvedOfficerRoute;
    });
  }

  Future<void> _assignSuggestedRoute({
    required String docId,
    required String reportLabel,
    required LatLng destination,
  }) async {
    if (!widget.isPoliceView ||
        !isValidMapLatLng(destination.latitude, destination.longitude)) {
      return;
    }
    final station = findNearestPoliceStation(destination);
    final approxKm = ProximityAlertService.calculateHaversineDistanceKm(
      station.coordinates,
      destination,
    );
    final officerOrigin = _currentUserLocation;
    final approxOfficerKm = ProximityAlertService.calculateHaversineDistanceKm(
      officerOrigin,
      destination,
    );
    final reqId = ++_officerRouteReqId;

    setState(() {
      _routedDocId = docId;
      _routedReportLabel = reportLabel;
      _routedDestination = destination;
      _activeSuggestedRoute = SuggestedDispatchRoute(
        station: station,
        points: [station.coordinates, destination],
        distanceKm: approxKm,
        etaMinutes: math.max(1, ((approxKm / 45.0) * 60.0).ceil()),
        isFallbackDirectLine: true,
      );
      _officerToCaseRoute = SuggestedDispatchRoute(
        station: station,
        points: [officerOrigin, destination],
        distanceKm: approxOfficerKm,
        etaMinutes: math.max(1, ((approxOfficerKm / 45.0) * 60.0).ceil()),
        isFallbackDirectLine: true,
      );
    });

    final results = await Future.wait<SuggestedDispatchRoute>([
      _routeService.getSuggestedRoute(
        station: station,
        destination: destination,
      ),
      _routeService.getOfficerRouteToCase(
        officerLocation: officerOrigin,
        caseLocation: destination,
      ),
    ]);
    if (!mounted || _routedDocId != docId) return;
    setState(() {
      _activeSuggestedRoute = results[0];
      if (reqId == _officerRouteReqId) {
        _officerToCaseRoute = results[1];
      }
    });
  }

  void _syncAutoSuggestedRoute(
    List<({String docId, Map<String, dynamic> data})> visibleEntries, {
    ({String docId, Map<String, dynamic> data})? prioritizedEntry,
  }) {
    if (!widget.isPoliceView) return;

    if (prioritizedEntry != null) {
      if (_lastAutoRoutedNewestDocId == prioritizedEntry.docId) return;

      final rawGeo = prioritizedEntry.data['GeoPoint'];
      if (rawGeo is! GeoPoint ||
          !isValidMapLatLng(rawGeo.latitude, rawGeo.longitude)) {
        return;
      }
      _lastAutoRoutedNewestDocId = prioritizedEntry.docId;
      final destination = LatLng(rawGeo.latitude, rawGeo.longitude);
      final label =
          (prioritizedEntry.data['ID'] ?? prioritizedEntry.docId).toString();

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _assignSuggestedRoute(
          docId: prioritizedEntry.docId,
          reportLabel: label,
          destination: destination,
        );
      });
      return;
    }

    final clearedAutoRoute = _lastAutoRoutedNewestDocId != null;
    if (clearedAutoRoute) {
      _lastAutoRoutedNewestDocId = null;
    }

    final currentStillVisible = _routedDocId != null &&
        visibleEntries.any((e) => e.docId == _routedDocId);

    if (_activeSuggestedRoute != null &&
        (clearedAutoRoute || !currentStillVisible)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _routedDocId = null;
          _routedDestination = null;
          _activeSuggestedRoute = null;
          _officerToCaseRoute = null;
        });
      });
    }
  }

  void _evaluateProximityAlerts(List<NearbyHotspot> nearbyHotspots) {
    if (_isAlertDialogOpen ||
        nearbyHotspots.isEmpty ||
        !LaunchSplashGate.isComplete.value) {
      return;
    }

    final List<NearbyHotspot> unalerted =
        _proximityService.extractUnalertedHotspots(nearbyHotspots);
    if (unalerted.isEmpty) return;

    final NearbyHotspot closest = unalerted.first;

    if (!_isAppInForeground) {
      final extraCount = unalerted.length - 1;
      final extraText = extraCount > 0 ? ' (+$extraCount more nearby)' : '';
      unawaited(
        showBackgroundProximityAlert(
          title: 'Proximity Safety Alert: ${closest.type}',
          body:
              '${closest.distanceKm.toStringAsFixed(2)} KM away (#${closest.reportId})$extraText',
        ),
      );
      return;
    }

    _isAlertDialogOpen = true;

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

  @override
  Widget build(BuildContext context) {
    if (widget.debugReportEntries != null) {
      return Scaffold(
        body: _buildMapBody(context, widget.debugReportEntries!),
      );
    }

    if (_reportsStream == null) {
      return Scaffold(
        body: _buildMapBody(context, const []),
      );
    }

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

          final snapData = snapshot.data;
          if (!identical(snapData, _lastReportsSnapshot)) {
            _lastReportsSnapshot = snapData;
            final docs = snapData?.docs ?? const [];
            _cachedReportEntries = docs
                .map(
                  (doc) => (
                    docId: doc.id,
                    data: doc.data() as Map<String, dynamic>? ??
                        <String, dynamic>{},
                  ),
                )
                .toList(growable: false);
          }
          return _buildMapBody(context, _cachedReportEntries);
        },
      ),
    );
  }

  Widget _buildMapBody(
    BuildContext context,
    List<({String docId, Map<String, dynamic> data})> reportEntries,
  ) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    final List<({String docId, Map<String, dynamic> data})> visibleEntries;
    ({String docId, Map<String, dynamic> data})? activePrioritizedEntry;

    if (widget.isPoliceView) {
      visibleEntries = filterPoliceMapEntries(
        reportEntries,
        prioritizedDocId: _prioritizedReportId,
      );
      final cleanPriority = _prioritizedReportId?.trim() ?? '';
      if (cleanPriority.isNotEmpty &&
          visibleEntries.length == 1 &&
          visibleEntries.first.docId == cleanPriority) {
        activePrioritizedEntry = visibleEntries.first;
      }
      _syncAutoSuggestedRoute(
        visibleEntries,
        prioritizedEntry: activePrioritizedEntry,
      );
    } else {
      visibleEntries = reportEntries;
    }

    final List<NearbyHotspot> nearbyHotspots =
        _proximityService.findHotspotsFromEntries(
      userLocation: _currentUserLocation,
      entries: visibleEntries,
    );
    _evaluateProximityAlerts(nearbyHotspots);

    final bool hasDanger = nearbyHotspots.isNotEmpty;
    final Color zoneBorderColor =
        hasDanger ? theme.colorScheme.primary : statusColors.radarAccent;
    final Color zoneFillColor = zoneBorderColor.withValues(alpha: 0.16);
    final activePoliceRoute =
        widget.isPoliceView ? _activeSuggestedRoute : null;
    final activeOfficerRoute =
        widget.isPoliceView ? _officerToCaseRoute : null;
    final activeOverlayRoute =
        widget.isPoliceView ? _activeSuggestedRoute : _civilianStationRoute;
    final activeRouteColor = widget.isPoliceView
        ? kPoliceDispatchRouteColor
        : kCivilianStationRouteColor;

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _currentUserLocation,
            initialZoom: 11.5,
            minZoom: kXRempitMinZoom,
            maxZoom: kXRempitMaxZoom,
            cameraConstraint: CameraConstraint.containCenter(
              bounds: kMalaysiaMapBounds,
            ),
            onTap: (tapPosition, tappedPoint) {
              if (!_canSimulateGps || !_isSimulationMode) return;
              if (!isValidMapLatLng(
                tappedPoint.latitude,
                tappedPoint.longitude,
              )) {
                return;
              }
              setState(() {
                _proximityService.resetAlertHistory();
                if (tappedPoint != _currentUserLocation) {
                  _userHeadingDegrees = calculateBearingDegrees(
                    _currentUserLocation,
                    tappedPoint,
                  );
                }
                _currentUserLocation = tappedPoint;
              });
              if (!widget.isPoliceView) {
                unawaited(_refreshCivilianRoute(tappedPoint));
              } else if (_routedDestination != null && _routedDocId != null) {
                unawaited(
                  _refreshOfficerToCaseRoute(
                    officerLocation: tappedPoint,
                    destination: _routedDestination!,
                    docId: _routedDocId!,
                  ),
                );
              }
            },
          ),
          children: [
            buildXRempitTileLayer(),
            XRempitMapOverlayLayer(
              circleCenter: (_showGeofenceRadius &&
                      isValidMapLatLng(
                        _currentUserLocation.latitude,
                        _currentUserLocation.longitude,
                      ))
                  ? _currentUserLocation
                  : null,
              circleRadiusMeters: 10000,
              circleFillColor: zoneFillColor,
              circleBorderColor: zoneBorderColor,
              circleBorderWidth: 2.5,
              routePoints: activeOverlayRoute?.points ?? const [],
              secondaryRoutePoints: activeOfficerRoute?.points ?? const [],
              routeColor: activeRouteColor,
            ),
            MarkerLayer(
              markers: kPenangPoliceStations.map((station) {
                final isHighlightedStation =
                    activeOverlayRoute?.station.id == station.id;
                return Marker(
                  width: 36,
                  height: 36,
                  point: station.coordinates,
                  child: PoliceStationMapMarker(
                    station: station,
                    isHighlighted: isHighlightedStation,
                    highlightColor: activeRouteColor,
                    onTap: () =>
                        showPoliceStationDetailSheet(context, station),
                  ),
                );
              }).toList(),
            ),
            MarkerLayer(
              markers: visibleEntries
                  .map((entry) {
                    final docId = entry.docId;
                    final data = entry.data;
                    final isVisibleMarker = widget.isPoliceView
                        ? shouldDisplayPoliceAssignedMapMarker(data)
                        : shouldDisplayPublicMapMarker(data);
                    if (!isVisibleMarker) return null;

                    final geo = data['GeoPoint'] as GeoPoint;
                    final point = LatLng(geo.latitude, geo.longitude);
                    final String status =
                        (data['Status'] ?? 'Pending').toString();
                    final String type =
                        (data['Type'] ?? 'Illegal Racing').toString();
                    final Color markerColor =
                        HotspotDetailSheet.colorForType(type);
                    final bool isSelected = selectedReportId == docId ||
                        (widget.isPoliceView && _routedDocId == docId);
                    final Timestamp? time = data['Time'] as Timestamp?;
                    final String imageUrl = extractReportImageUrl(data);
                    final String reportLabel = (data['ID'] ?? docId).toString();

                    return Marker(
                      width: 40,
                      height: 40,
                      point: point,
                      child: GestureDetector(
                        onTap: () async {
                          setState(() => selectedReportId = docId);
                          if (widget.isPoliceView) {
                            unawaited(
                              _assignSuggestedRoute(
                                docId: docId,
                                reportLabel: reportLabel,
                                destination: point,
                              ),
                            );
                          }
                          final double distKm = ProximityAlertService
                              .calculateHaversineDistanceKm(
                            _currentUserLocation,
                            point,
                          );
                          await HotspotDetailSheet.show(
                            context: context,
                            reportId: reportLabel,
                            type: type,
                            details: (data['Details'] ?? '').toString(),
                            locationName:
                                (data['Location'] ?? '').toString().trim(),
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
                          scale: isSelected ? 1.25 : 1.0,
                          child: Container(
                            decoration: BoxDecoration(
                              color: markerColor,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: 2.0,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black26,
                                  blurRadius: 4,
                                  offset: Offset(0, 2),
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
                  width: 38,
                  height: 38,
                  point: _currentUserLocation,
                  child: Tooltip(
                    message: _isSimulationMode
                        ? 'Simulated GPS (Tap map to move)'
                        : 'Your Location',
                    child: WazeNavigationMarker(
                      headingDegrees: _userHeadingDegrees,
                      isSimulated: _isSimulationMode,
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ProximityStatusBanner(
                nearbyHotspots: nearbyHotspots,
                onTapNearest: nearbyHotspots.isNotEmpty
                    ? () => _mapController.move(
                          nearbyHotspots.first.coordinates,
                          14.5,
                        )
                    : null,
              ),
              if (widget.isPoliceView && activePrioritizedEntry != null) ...[
                const SizedBox(height: 8),
                Material(
                  elevation: 3,
                  borderRadius: BorderRadius.circular(14),
                  color: theme.colorScheme.surface.withValues(alpha: 0.96),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: theme.colorScheme.primary.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.push_pin,
                          size: 15,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Prioritized: #${(activePrioritizedEntry.data['ID'] ?? activePrioritizedEntry.docId).toString()}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: _clearPrioritizedCase,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            child: Text(
                              'Show All',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (widget.isPoliceView && activePoliceRoute != null) ...[
                const SizedBox(height: 8),
                Material(
                  elevation: 3,
                  borderRadius: BorderRadius.circular(14),
                  color: theme.colorScheme.surface.withValues(alpha: 0.96),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _routedDestination == null
                        ? null
                        : () => _mapController.move(
                              _routedDestination!,
                              13.5,
                            ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color:
                              kPoliceDispatchRouteColor.withValues(alpha: 0.55),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.alt_route_rounded,
                            size: 18,
                            color: kPoliceDispatchRouteColor,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Suggested Police Route · #$_routedReportLabel',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: theme.colorScheme.primary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  'Station: ${activePoliceRoute.station.name} (${activePoliceRoute.station.assignedOfficerName}) · '
                                  '${activePoliceRoute.distanceKm.toStringAsFixed(1)} km (~${activePoliceRoute.etaMinutes} min)',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (activeOfficerRoute != null)
                                  Text(
                                    'Your Patrol → Case: '
                                    '${activeOfficerRoute.distanceKm.toStringAsFixed(1)} km (~${activeOfficerRoute.etaMinutes} min)',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: theme.colorScheme.onSurface,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          InkWell(
                            onTap: () {
                              setState(() {
                                _routedDocId = null;
                                _routedDestination = null;
                                _activeSuggestedRoute = null;
                                _officerToCaseRoute = null;
                              });
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(
                                Icons.close,
                                size: 15,
                                color: statusColors.mutedText,
                              ),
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
                right: 68,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: MapLegendDrawer(
                    items: [
                      MapLegendItem(
                        color:
                            HotspotDetailSheet.colorForType('Illegal Racing'),
                        label: 'Racing',
                      ),
                      MapLegendItem(
                        color: HotspotDetailSheet.colorForType('Accident'),
                        label: 'Accident',
                      ),
                      MapLegendItem(
                        color: HotspotDetailSheet.colorForType('Gathering'),
                        label: 'Gathering',
                      ),
                      MapLegendItem(
                        color: HotspotDetailSheet.colorForType('Other'),
                        label: 'Other',
                      ),
                      const MapLegendItem(
                        color: Color(0xFF1E3A8A),
                        label: 'Police Station',
                      ),
                      MapLegendItem(
                        color: activeRouteColor,
                        label: widget.isPoliceView
                            ? 'Police Route'
                            : 'Nearest Station',
                      ),
                    ],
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
                      heroTag: null,
                      backgroundColor: theme.colorScheme.surface,
                      foregroundColor: theme.colorScheme.onSurface,
                      onPressed: () => _zoomBy(1.0),
                      child: const Icon(Icons.add),
                    ),
                    const SizedBox(height: 6),
                    FloatingActionButton.small(
                      heroTag: null,
                      backgroundColor: theme.colorScheme.surface,
                      foregroundColor: theme.colorScheme.onSurface,
                      onPressed: () => _zoomBy(-1.0),
                      child: const Icon(Icons.remove),
                    ),
                    const SizedBox(height: 8),
                    FloatingActionButton.small(
                      heroTag: null,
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
  }
}
