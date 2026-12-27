import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

import 'package:xrempit/Components/map_overlay_layer.dart';
import 'package:xrempit/Models/police_station.dart';
import 'package:xrempit/Pages/heatmap_screen.dart';
import 'package:xrempit/Services/route_suggestion_service.dart';
import 'package:xrempit/Theme/app_theme.dart';

void main() {
  group('Penang Police Stations & Officer Assignment', () {
    test('all Penang stations have valid coordinates and a dedicated unique officer', () {
      expect(kPenangPoliceStations.length, greaterThanOrEqualTo(8));

      final officerNames = <String>{};
      final officerBadges = <String>{};

      for (final station in kPenangPoliceStations) {
        expect(station.id, isNotEmpty);
        expect(station.name, isNotEmpty);
        expect(station.district, isNotEmpty);
        expect(
          isValidMapLatLng(
            station.coordinates.latitude,
            station.coordinates.longitude,
          ),
          isTrue,
          reason: '${station.name} must have valid Penang map coordinates',
        );
        expect(station.assignedOfficerName.trim(), isNotEmpty);
        expect(station.assignedOfficerBadge.trim(), isNotEmpty);
        expect(officerNames.add(station.assignedOfficerName), isTrue);
        expect(officerBadges.add(station.assignedOfficerBadge), isTrue);
      }
    });

    test('findNearestPoliceStation matches closest Penang station accurately', () {
      // Near USM Minden campus
      final nearUsm = findNearestPoliceStation(const LatLng(5.3542, 100.3008));
      expect(nearUsm.name, contains('Sungai Nibong'));

      // Near Komtar / Patani Road George Town
      final nearGeorgetown =
          findNearestPoliceStation(const LatLng(5.4141, 100.3230));
      expect(nearGeorgetown.name, contains('Timur Laut'));

      // Near Bukit Mertajam / Bandar Perda
      final nearBm = findNearestPoliceStation(const LatLng(5.3660, 100.4350));
      expect(nearBm.name, contains('Seberang Perai Tengah'));
    });
  });

  group('RouteSuggestionService', () {
    test('fetches road polyline from OSRM GeoJSON and caches result', () async {
      var callCount = 0;
      final mockClient = MockClient((request) async {
        callCount++;
        expect(request.url.host, 'router.project-osrm.org');
        return http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'distance': 2450.0,
                'duration': 310.0,
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    [100.2995, 5.3418],
                    [100.3001, 5.3480],
                    [100.3008, 5.3542],
                  ],
                },
              },
            ],
          }),
          200,
        );
      });

      final service = RouteSuggestionService(httpClient: mockClient);
      final station = findNearestPoliceStation(const LatLng(5.3542, 100.3008));
      const incident = LatLng(5.3542, 100.3008);

      final route = await service.getSuggestedRoute(
        station: station,
        destination: incident,
      );

      expect(route.points.length, 3);
      expect(route.points.first, const LatLng(5.3418, 100.2995));
      expect(route.points.last, const LatLng(5.3542, 100.3008));
      expect(route.distanceKm, closeTo(2.45, 0.01));
      expect(route.etaMinutes, 6);
      expect(route.isFallbackDirectLine, isFalse);

      // Second request hits cache without extra network call
      final cached = await service.getSuggestedRoute(
        station: station,
        destination: incident,
      );
      expect(cached.points.length, 3);
      expect(callCount, 1);
    });

    test('falls back to direct red line when network fails', () async {
      final failingClient = MockClient((_) async {
        throw Exception('Offline');
      });

      final service = RouteSuggestionService(httpClient: failingClient);
      final station = kPenangPoliceStations.first;
      const incident = LatLng(5.3542, 100.3008);

      final route = await service.getSuggestedRoute(
        station: station,
        destination: incident,
      );

      expect(route.isFallbackDirectLine, isTrue);
      expect(route.points, [station.coordinates, incident]);
      expect(route.distanceKm, greaterThan(0));
      expect(route.etaMinutes, greaterThanOrEqualTo(1));
    });

    test('getCivilianRouteToNearestStation routes from user location to nearest Penang station', () async {
      late Uri requestedUri;
      final mockClient = MockClient((request) async {
        requestedUri = request.url;
        return http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'distance': 1900.0,
                'duration': 240.0,
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    [100.3008, 5.3542],
                    [100.3000, 5.3475],
                    [100.2995, 5.3418],
                  ],
                },
              },
            ],
          }),
          200,
        );
      });

      final service = RouteSuggestionService(httpClient: mockClient);
      const userLoc = LatLng(5.3542, 100.3008);
      final route = await service.getCivilianRouteToNearestStation(userLoc);

      expect(route.station.name, contains('Sungai Nibong'));
      // Origin in OSRM URL must be user location first, then station second
      expect(requestedUri.path, contains('100.3008,5.3542;100.2995,5.3418'));
      expect(route.points.first, userLoc);
      expect(route.points.last, route.station.coordinates);
      expect(route.isFallbackDirectLine, isFalse);
    });

    test('getOfficerRouteToCase routes from police officer location to case location', () async {
      late Uri requestedUri;
      final mockClient = MockClient((request) async {
        requestedUri = request.url;
        return http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'distance': 1250.0,
                'duration': 160.0,
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    [100.3008, 5.3542],
                    [100.2975, 5.3560],
                    [100.2940, 5.3575],
                  ],
                },
              },
            ],
          }),
          200,
        );
      });

      final service = RouteSuggestionService(httpClient: mockClient);
      const officerLoc = LatLng(5.3542, 100.3008);
      const caseLoc = LatLng(5.3575, 100.2940);

      final route = await service.getOfficerRouteToCase(
        officerLocation: officerLoc,
        caseLocation: caseLoc,
      );

      expect(requestedUri.path, contains('100.3008,5.3542;100.294,5.3575'));
      expect(route.points.first, officerLoc);
      expect(route.points.last, caseLoc);
      expect(route.isFallbackDirectLine, isFalse);
    });
  });

  group('Waze arrow bearing & map station/route widgets', () {
    test('calculateBearingDegrees computes heading for North, East, South, West', () {
      const origin = LatLng(5.3500, 100.3000);
      expect(
        calculateBearingDegrees(origin, const LatLng(5.3600, 100.3000)),
        closeTo(0.0, 1.0),
      );
      expect(
        calculateBearingDegrees(origin, const LatLng(5.3500, 100.3100)),
        closeTo(90.0, 1.0),
      );
      expect(
        calculateBearingDegrees(origin, const LatLng(5.3400, 100.3000)),
        closeTo(180.0, 1.0),
      );
      expect(
        calculateBearingDegrees(origin, const LatLng(5.3500, 100.2900)),
        closeTo(270.0, 1.0),
      );
    });

    test('pickAutoRoutedReportMapEntry selects newest visible active case', () {
      final now = DateTime(2026, 12, 24, 22, 0);
      final picked = pickAutoRoutedReportMapEntry(
        [
          (
            docId: 'old-pending',
            data: {
              'ID': 'ILL0001',
              'Status': 'Pending',
              'GeoPoint': const GeoPoint(5.3510, 100.3010),
              'Time': Timestamp.fromDate(now.subtract(const Duration(hours: 3))),
            },
          ),
          (
            docId: 'newest-pending',
            data: {
              'ID': 'ILL0002',
              'Status': 'Pending',
              'GeoPoint': const GeoPoint(5.3542, 100.3008),
              'Time': Timestamp.fromDate(now.subtract(const Duration(minutes: 5))),
            },
          ),
          (
            docId: 'resolved-newer',
            data: {
              'ID': 'ILL0003',
              'Status': 'Resolved',
              'GeoPoint': const GeoPoint(5.3550, 100.3020),
              'Time': Timestamp.fromDate(now.subtract(const Duration(minutes: 1))),
            },
          ),
        ],
        now: now,
      );

      expect(picked, isNotNull);
      expect(picked!.docId, 'newest-pending');
    });

    test(
        'filterPoliceMapEntries returns only prioritized active case or all assigned active cases',
        () {
      final entries = <({String docId, Map<String, dynamic> data})>[
        (
          docId: 'case-1',
          data: {
            'ID': 'ILL0001',
            'Status': 'Pending',
            'GeoPoint': const GeoPoint(5.3510, 100.3010),
          },
        ),
        (
          docId: 'case-2',
          data: {
            'ID': 'ILL0002',
            'Status': 'In Progress',
            'GeoPoint': const GeoPoint(5.3542, 100.3008),
          },
        ),
        (
          docId: 'case-resolved',
          data: {
            'ID': 'ILL0003',
            'Status': 'Resolved',
            'GeoPoint': const GeoPoint(5.3550, 100.3020),
          },
        ),
      ];

      final allActive = filterPoliceMapEntries(entries);
      expect(allActive.map((e) => e.docId).toList(), ['case-1', 'case-2']);

      final onlyPrioritized =
          filterPoliceMapEntries(entries, prioritizedDocId: 'case-2');
      expect(onlyPrioritized.map((e) => e.docId).toList(), ['case-2']);

      // Stale/resolved priority falls back to all active assigned cases
      final fallback =
          filterPoliceMapEntries(entries, prioritizedDocId: 'case-resolved');
      expect(fallback.map((e) => e.docId).toList(), ['case-1', 'case-2']);
    });

    testWidgets(
        'XRempitMapOverlayLayer, PoliceStationMarker, and WazeNavigationMarker paint circle & red route without workAcrossWorlds',
        (WidgetTester tester) async {
      final station = kPenangPoliceStations.first;
      var tappedStation = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: FlutterMap(
              options: const MapOptions(
                initialCenter: LatLng(5.3542, 100.3008),
                initialZoom: 12.0,
              ),
              children: [
                XRempitMapOverlayLayer(
                  circleCenter: const LatLng(5.3542, 100.3008),
                  circleRadiusMeters: 10000,
                  circleFillColor: Colors.blue.withValues(alpha: 0.16),
                  circleBorderColor: Colors.blue,
                  routePoints: [
                    station.coordinates,
                    const LatLng(5.3480, 100.3001),
                    const LatLng(5.3542, 100.3008),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      width: 38,
                      height: 38,
                      point: station.coordinates,
                      child: PoliceStationMapMarker(
                        station: station,
                        isHighlighted: true,
                        onTap: () => tappedStation = true,
                      ),
                    ),
                    const Marker(
                      width: 38,
                      height: 38,
                      point: LatLng(5.3542, 100.3008),
                      child: WazeNavigationMarker(
                        headingDegrees: 45.0,
                        isSimulated: false,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(XRempitMapOverlayLayer), findsOneWidget);
      expect(find.byType(PoliceStationMapMarker), findsOneWidget);
      expect(find.byType(WazeNavigationMarker), findsOneWidget);
      expect(find.byIcon(Icons.local_police), findsOneWidget);
      expect(find.byIcon(Icons.navigation_rounded), findsOneWidget);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(200, 200));
      addTearDown(mouse.removePointer);
      await tester.pump();
      await mouse.moveTo(const Offset(400, 300));
      await tester.pump();

      await tester.tap(find.byType(PoliceStationMapMarker));
      await tester.pump();
      expect(tappedStation, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'HeatmapScreen shows green user-to-station path for civilians and red station-to-case path + banner only for police',
        (WidgetTester tester) async {
      final failingClient = MockClient((_) async => throw Exception('offline'));
      final routeService = RouteSuggestionService(httpClient: failingClient);
      final sampleCases = <({String docId, Map<String, dynamic> data})>[
        (
          docId: 'case-39',
          data: {
            'ID': 'ILL0039',
            'Type': 'Illegal Racing',
            'Status': 'Pending',
            'Location': 'Bukit Gambir',
            'Details': 'Street racing reported',
            'GeoPoint': const GeoPoint(5.3575, 100.2940),
            'Time': Timestamp.fromDate(DateTime.now()),
          },
        ),
      ];

      // 1. Civilian View (default isPoliceView: false)
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: HeatmapScreen(
            isPoliceView: false,
            routeService: routeService,
            debugReportEntries: sampleCases,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.byType(PoliceStationMapMarker),
        findsNWidgets(kPenangPoliceStations.length),
      );
      expect(find.textContaining('Suggested Police Route'), findsNothing);

      final civilianOverlay = tester.widget<XRempitMapOverlayLayer>(
        find.byType(XRempitMapOverlayLayer),
      );
      expect(civilianOverlay.routeColor, kCivilianStationRouteColor);
      expect(civilianOverlay.routePoints.length, greaterThanOrEqualTo(2));
      expect(
        civilianOverlay.routePoints.first,
        const LatLng(5.3542, 100.3008),
      );
      expect(
        civilianOverlay.routePoints.last,
        findNearestPoliceStation(const LatLng(5.3542, 100.3008)).coordinates,
      );
      expect(civilianOverlay.secondaryRoutePoints, isEmpty);

      // Dismiss any proximity alert dialog if scheduled
      await tester.pump(const Duration(seconds: 4));

      // 2. Police Officer View without prioritized case: shows all assigned markers, no auto-route until tap
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: HeatmapScreen(
            isPoliceView: true,
            routeService: routeService,
            debugReportEntries: sampleCases,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.byType(PoliceStationMapMarker),
        findsNWidgets(kPenangPoliceStations.length),
      );
      expect(find.textContaining('Suggested Police Route'), findsNothing);
      final unprioritizedOverlay = tester.widget<XRempitMapOverlayLayer>(
        find.byType(XRempitMapOverlayLayer),
      );
      expect(unprioritizedOverlay.routePoints, isEmpty);
      expect(unprioritizedOverlay.secondaryRoutePoints, isEmpty);

      await tester.pump(const Duration(seconds: 4));

      // 3. Police Officer View WITH prioritized case: filters map & auto-draws dual red routes
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: HeatmapScreen(
            isPoliceView: true,
            routeService: routeService,
            debugReportEntries: sampleCases,
            debugPrioritizedReportId: 'case-39',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.textContaining('Prioritized: #ILL0039'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Suggested Police Route · #ILL0039'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Balai Polis Sungai Nibong (Insp. Nurul Aina)'),
        findsOneWidget,
      );

      final policeOverlay = tester.widget<XRempitMapOverlayLayer>(
        find.byType(XRempitMapOverlayLayer),
      );
      expect(policeOverlay.routeColor, kPoliceDispatchRouteColor);
      expect(policeOverlay.routePoints.length, greaterThanOrEqualTo(2));
      expect(
        policeOverlay.routePoints.first,
        findNearestPoliceStation(const LatLng(5.3575, 100.2940)).coordinates,
      );
      expect(
        policeOverlay.routePoints.last,
        const LatLng(5.3575, 100.2940),
      );
      // 2nd red path: police officer current location -> case location
      expect(policeOverlay.secondaryRoutePoints.length, greaterThanOrEqualTo(2));
      expect(
        policeOverlay.secondaryRoutePoints.first,
        const LatLng(5.3542, 100.3008),
      );
      expect(
        policeOverlay.secondaryRoutePoints.last,
        const LatLng(5.3575, 100.2940),
      );

      await tester.pump(const Duration(seconds: 4));
      expect(tester.takeException(), isNull);
    });
  });
}
