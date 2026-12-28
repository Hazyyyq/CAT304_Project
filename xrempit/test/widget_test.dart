import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

import 'package:xrempit/Admins/admin_archive_tab.dart';
import 'package:xrempit/Admins/admin_case_detail.dart';
import 'package:xrempit/Admins/admin_home.dart';
import 'package:xrempit/Admins/admin_map_tab.dart';
import 'package:xrempit/Components/button_mng.dart';
import 'package:xrempit/Components/comment_message_tile.dart';
import 'package:xrempit/Components/hotspot_detail_sheet.dart';
import 'package:xrempit/Components/dev_user_switcher.dart';
import 'package:xrempit/Components/launch_splash_gate.dart';
import 'package:xrempit/Components/map_overlay_layer.dart';
import 'package:xrempit/Components/map_tile_layer.dart';
import 'package:xrempit/Components/profile_block.dart';
import 'package:xrempit/Components/proximity_alert_dialog.dart';
import 'package:xrempit/Components/report_block.dart';
import 'package:xrempit/Components/report_image_preview.dart';
import 'package:xrempit/Components/status_pill.dart';
import 'package:xrempit/Components/text_file_mng.dart';
import 'package:xrempit/Components/xrempit_logo.dart';
import 'package:xrempit/Pages/comment_screen.dart';
import 'package:xrempit/Pages/heatmap_screen.dart';
import 'package:xrempit/Pages/login_screen.dart';
import 'package:xrempit/Pages/report_list_screen.dart';
import 'package:xrempit/Pages/report_screen.dart';
import 'package:xrempit/Services/admin_audit_service.dart';
import 'package:xrempit/Services/ai_detection_service.dart';
import 'package:xrempit/Services/comment_service.dart';
import 'package:xrempit/Services/fetch_report_service.dart';
import 'package:xrempit/Services/proximity_alert_service.dart';
import 'package:xrempit/Services/report_media_service.dart';
import 'package:xrempit/Theme/app_theme.dart';
import 'package:xrempit/main.dart';

void main() {
  testWidgets('ButtonMng renders label and triggers onTap',
      (WidgetTester tester) async {
    var tapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ButtonMng(
            text: 'Sign In',
            onTap: () => tapped = true,
          ),
        ),
      ),
    );

    expect(find.text('Sign In'), findsOneWidget);
    await tester.tap(find.text('Sign In'));
    expect(tapped, isTrue);
  });

  testWidgets('TextFieldMng applies hintText and obscureText',
      (WidgetTester tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextFieldMng(
            controller: controller,
            hintText: 'Password',
            obscureText: true,
          ),
        ),
      ),
    );

    expect(find.text('Password'), findsOneWidget);
    final textField = tester.widget<TextField>(find.byType(TextField));
    expect(textField.obscureText, isTrue);
  });

  testWidgets('ReportBlock displays report metadata',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReportBlock(
            reportId: 'ILL0001',
            title: 'Illegal Racing',
            description: 'Late night street racing',
            date: '2026-12-03',
            status: 'Pending',
            location: 'Main Road',
            time: '00:00:00',
            type: 'Illegal Racing',
          ),
        ),
      ),
    );

    expect(find.text('ILL0001'), findsOneWidget);
    expect(find.text('Illegal Racing'), findsOneWidget);
    expect(find.text('PENDING'), findsOneWidget);
    expect(find.text('Late night street racing'), findsOneWidget);
    expect(find.text('Comments'), findsOneWidget);
    expect(find.text('Updates & Comments'), findsNothing);
    expect(find.text('Google Maps'), findsNothing);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReportBlock(
            reportId: 'ILL0002',
            title: 'Illegal Racing',
            description: '',
            date: '2026-12-03',
            status: 'Pending',
            location: '',
            time: '00:00:00',
            type: 'Illegal Racing',
            geoPoint: GeoPoint(5.3542, 100.3008),
          ),
        ),
      ),
    );

    expect(find.text('N/A'), findsOneWidget);
    expect(find.text('GPS pin recorded'), findsNothing);
    expect(find.text('Google Maps'), findsOneWidget);
  });

  testWidgets('ButtonMng disables tap and shows spinner when isLoading',
      (WidgetTester tester) async {
    var tapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: ButtonMng(
            text: 'Submitting',
            isLoading: true,
            onTap: () => tapped = true,
          ),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(ButtonMng));
    expect(tapped, isFalse);
  });

  testWidgets('ReportBlock and ProfileBlock render cleanly at 320px dark mode',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  ReportBlock(
                    reportId: 'ILL0009',
                    title: 'Illegal Racing',
                    description:
                        'Very long incident description with many words to ensure wrapping behaves properly on narrow screens.',
                    date: '2026-12-10',
                    status: 'Unresolved',
                    location: 'Jalan Sultan Azlan Shah near USM Penang gate',
                    time: '23:45:00',
                    type: 'Illegal Racing',
                  ),
                  ProfileBlock(
                    text: 'Email',
                    detailsText: 'very.long.student.email.address@student.usm.my',
                    typeDetails: 'email',
                    isEditable: false,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('UNRESOLVED'), findsOneWidget);
    expect(find.text('ILL0009'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('reportPriorityRank orders Pending, In Progress, Unresolved, Resolved', () {
    expect(reportPriorityRank('Pending'), 0);
    expect(reportPriorityRank('In Progress'), 1);
    expect(reportPriorityRank('Unresolved'), 2);
    expect(reportPriorityRank('Resolved'), 3);
    expect(reportPriorityRank('Solved'), 3);
  });

  testWidgets('AppTheme provides Light, Dark, and fallback status colors',
      (WidgetTester tester) async {
    final light = AppTheme.light();
    final dark = AppTheme.dark();

    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.colorScheme.primary, const Color(0xFFC81E1E));
    expect(dark.colorScheme.primary, const Color(0xFFE03131));
    expect(light.scaffoldBackgroundColor, isNot(light.colorScheme.surface));
    expect(dark.scaffoldBackgroundColor, isNot(dark.colorScheme.surface));

    final lightExt = light.extension<XRempitStatusColors>()!;
    final darkExt = dark.extension<XRempitStatusColors>()!;
    expect(lightExt.inputFill, isNot(lightExt.cardBorder));
    expect(darkExt.inputFill, isNot(darkExt.cardBorder));
    expect(appThemeMode.value, ThemeMode.system);

    late XRempitStatusColors fallbackColors;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            fallbackColors = XRempitStatusColors.of(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(fallbackColors.unresolved, const Color(0xFFC81E1E));
    expect(fallbackColors.solved, const Color(0xFF047857));
  });

  testWidgets('StatusPill renders IN PROGRESS, RESOLVED, and UNRESOLVED labels',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              StatusPill(status: 'In Progress'),
              StatusPill(status: 'Resolved'),
              StatusPill(status: 'Unresolved'),
            ],
          ),
        ),
      ),
    );

    expect(find.text('IN PROGRESS'), findsOneWidget);
    expect(find.text('RESOLVED'), findsOneWidget);
    expect(find.text('UNRESOLVED'), findsOneWidget);
  });

  testWidgets('XRempitBrandMark renders X and Rempit wordmark',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: XRempitBrandMark(),
        ),
      ),
    );

    expect(find.text('XRempit'), findsOneWidget);
  });

  test('24-hour expiry, AdminReportItem defaults, and filter helpers work', () {
    final now = DateTime(2026, 12, 11, 12, 0);
    expect(
      isReportOlderThan24Hours(now.subtract(const Duration(hours: 23, minutes: 59)), now: now),
      isFalse,
    );
    expect(
      isReportOlderThan24Hours(now.subtract(const Duration(hours: 24)), now: now),
      isTrue,
    );

    final item = AdminReportItem.fromMap('doc1', {
      'ID': 'ILL0001',
      'Type': 'Illegal Racing',
      'Status': 'Pending',
      'Username': 'Ali',
      'Location': 'Gelugor',
      'Details': 'Convoys near gate',
    });

    expect(item.hasServerTime, isFalse);
    expect(item.aiViolations, isEmpty);
    expect(item.imageURL, '');
    expect(item.evidenceURL, '');
    expect(matchesArchiveSearch(item, 'ill0001'), isTrue);
    expect(matchesArchiveSearch(item, 'gelugor'), isTrue);
    expect(matchesArchiveSearch(item, 'missing'), isFalse);

    expect(matchesReportFilter('All', 'Pending', 'Illegal Racing'), isTrue);
    expect(
      matchesAdminFilter('All Active (<24h)', 'Pending', isOlderThan24h: true),
      isFalse,
    );
    expect(
      matchesAdminFilter('All Active', 'In Progress', isOlderThan24h: true),
      isTrue,
    );
    expect(
      matchesAdminFilter('>24h', 'Unresolved', isOlderThan24h: true),
      isTrue,
    );
    expect(matchesReportFilter('Resolved', 'Resolved', 'Other'), isTrue);
    expect(matchesReportFilter('Resolved', 'Solved', 'Other'), isTrue);
    expect(matchesReportFilter('In Progress', 'Pending', 'Other'), isFalse);
    expect(matchesCategoryFilter('Illegal Racing', 'Illegal Racing'), isTrue);
    expect(matchesCategoryFilter('Accident', 'Gathering'), isFalse);
  });

  testWidgets('LoginScreen ThemeToggleButton remains tappable on short 320x420 viewport',
      (WidgetTester tester) async {
    appThemeMode.value = ThemeMode.light;
    addTearDown(() => appThemeMode.value = ThemeMode.system);

    tester.view.physicalSize = const Size(320, 420);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ValueListenableBuilder<ThemeMode>(
        valueListenable: appThemeMode,
        builder: (context, mode, _) {
          return MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: mode,
            home: const LoginScreen(onTap: null),
          );
        },
      ),
    );

    await tester.tap(find.byType(ThemeToggleButton));
    await tester.pumpAndSettle();

    expect(appThemeMode.value, ThemeMode.dark);
  });

  testWidgets('HomeActionDock and ReportScreen buttons stay single-line at 320px width',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Column(
            children: [
              const Expanded(child: ReportScreen()),
              HomeActionDock(
                onReportsPressed: () {},
                onReportSightingPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );

    final liveReportsText = tester.widget<Text>(
      find.descendant(
        of: find.byType(HomeActionDock),
        matching: find.text('Live Reports'),
      ),
    );
    final reportSightingText = tester.widget<Text>(
      find.descendant(
        of: find.byType(HomeActionDock),
        matching: find.text('Report Sighting'),
      ),
    );
    final takePhotoText = tester.widget<Text>(find.text('Take Photo'));

    expect(liveReportsText.maxLines, 1);
    expect(reportSightingText.maxLines, 1);
    expect(takePhotoText.maxLines, 1);
    expect(tester.takeException(), isNull);
  });

  test('isValidMapLatLng rejects (0,0), non-finite, and polar/out-of-range coordinates', () {
    expect(isValidMapLatLng(5.3542, 100.3008), isTrue);
    expect(isValidMapLatLng(0, 0), isFalse);
    expect(isValidMapLatLng(double.nan, 100.3), isFalse);
    expect(isValidMapLatLng(5.35, double.infinity), isFalse);
    expect(isValidMapLatLng(84.5, 100.3), isFalse);
    expect(isValidMapLatLng(-84.5, 100.3), isFalse);
    expect(isValidMapLatLng(90.0, 100.3), isFalse);
    expect(isValidMapLatLng(-86.0, 100.3), isFalse);
    expect(isValidMapLatLng(5.35, 181.0), isFalse);
  });

  testWidgets(
      'FlutterMap with non-interactive CircleLayer and containCenter handles mouse hover without MouseTracker errors',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(2560, 1440);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final reports = <AdminReportItem>[
      AdminReportItem(
        docId: 'valid-1',
        reportId: 'ILL0001',
        type: 'Illegal Racing',
        location: 'USM',
        description: 'Valid pin',
        status: 'Pending',
        timestamp: DateTime.now(),
        hasServerTime: true,
        imageURL: '',
        geoPoint: const GeoPoint(5.3542, 100.3008),
      ),
      AdminReportItem(
        docId: 'polar-bad',
        reportId: 'ILL0002',
        type: 'Illegal Racing',
        location: 'Bad Polar Pin',
        description: 'Near Mercator singularity',
        status: 'Pending',
        timestamp: DateTime.now(),
        hasServerTime: true,
        imageURL: '',
        geoPoint: const GeoPoint(84.9, 100.3008),
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Column(
            children: [
              Expanded(
                child: AdminMapTab(
                  reports: reports,
                  onInspect: (_) {},
                  onOpenExternalMap: (_) async {},
                ),
              ),
              SizedBox(
                height: 240,
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: const LatLng(5.3542, 100.3008),
                    initialZoom: 4.0,
                    minZoom: 4.0,
                    maxZoom: 18.5,
                    cameraConstraint: CameraConstraint.containCenter(
                      bounds: LatLngBounds(
                        const LatLng(-80.0, -180.0),
                        const LatLng(80.0, 180.0),
                      ),
                    ),
                  ),
                  children: [
                    XRempitMapOverlayLayer(
                      circleCenter: const LatLng(5.3542, 100.3008),
                      circleRadiusMeters: 10000,
                      circleFillColor: Colors.blue.withValues(alpha: 0.16),
                      circleBorderColor: Colors.blue,
                      circleBorderWidth: 2.5,
                      routePoints: const [
                        LatLng(5.3418, 100.2995),
                        LatLng(5.3542, 100.3008),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Current Active (1)'), findsOneWidget);
    expect(find.text('Legend'), findsOneWidget);
    expect(find.text('Racing'), findsOneWidget);
    await tester.tap(find.text('Legend'));
    await tester.pumpAndSettle();
    expect(find.text('Racing'), findsNothing);
    await tester.tap(find.text('Legend'));
    await tester.pumpAndSettle();
    expect(find.text('Racing'), findsOneWidget);
    expect(find.byIcon(Icons.two_wheeler), findsNothing);
    expect(
      find.byIcon(HotspotDetailSheet.iconForType('Illegal Racing')),
      findsOneWidget,
    );

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(400, 300));
    addTearDown(mouse.removePointer);
    await tester.pump();
    await mouse.moveTo(const Offset(900, 600));
    await tester.pump();
    await mouse.moveTo(const Offset(1200, 1300));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  test('shouldDisplayPublicMapMarker shows Pending and In Progress (<24h) and hides others', () {
    final now = DateTime(2026, 12, 11, 12, 0);
    const point = GeoPoint(5.3542, 100.3008);

    expect(
      shouldDisplayPublicMapMarker({
        'Status': 'Pending',
        'GeoPoint': point,
        'Time': Timestamp.fromDate(now.subtract(const Duration(hours: 2))),
      }, now: now),
      isTrue,
    );
    expect(
      shouldDisplayPublicMapMarker({
        'Status': 'In Progress',
        'GeoPoint': point,
        'Time': Timestamp.fromDate(now.subtract(const Duration(hours: 2))),
      }, now: now),
      isTrue,
    );
    expect(
      shouldDisplayPublicMapMarker({
        'Status': 'Pending',
        'GeoPoint': point,
      }, now: now),
      isTrue,
    );
    expect(
      shouldDisplayPublicMapMarker({
        'Status': 'In Progress',
        'GeoPoint': point,
        'Time': Timestamp.fromDate(now.subtract(const Duration(hours: 24))),
      }, now: now),
      isFalse,
    );
    expect(
      shouldDisplayPublicMapMarker({
        'Status': 'Pending',
        'GeoPoint': point,
        'Time': Timestamp.fromDate(now.subtract(const Duration(hours: 24))),
      }, now: now),
      isFalse,
    );
    expect(
      shouldDisplayPublicMapMarker({
        'Status': 'Unresolved',
        'GeoPoint': point,
        'Time': Timestamp.fromDate(now.subtract(const Duration(hours: 1))),
      }, now: now),
      isFalse,
    );
    expect(
      shouldDisplayPublicMapMarker({
        'Status': 'Solved',
        'GeoPoint': point,
        'Time': Timestamp.fromDate(now.subtract(const Duration(hours: 1))),
      }, now: now),
      isFalse,
    );
    expect(
      shouldDisplayPublicMapMarker({
        'Status': 'Pending',
        'Time': Timestamp.fromDate(now),
      }, now: now),
      isFalse,
    );
    expect(
      XRempitStatusColors.lightDefaults.colorForStatus('In Progress'),
      XRempitStatusColors.lightDefaults.inProgress,
    );
    expect(
      XRempitStatusColors.darkDefaults.colorForStatus('In Progress'),
      XRempitStatusColors.darkDefaults.inProgress,
    );
  });

  test('adminAuditStatuses and buildAuditLogPayload produce expected schema', () {
    expect(
      adminAuditStatuses,
      const ['Pending', 'In Progress', 'Resolved', 'Unresolved'],
    );
    expect(normalizeAuditStatus('Solved'), 'Resolved');
    expect(normalizeAuditStatus('Resolved'), 'Resolved');

    final payload = buildAuditLogPayload(
      fromStatus: 'Pending',
      toStatus: 'In Progress',
      changedBy: 'admin-uid-1',
      changedByName: 'HQ Officer',
      note: '  Dispatched patrol unit  ',
      timestamp: 'server-ts',
    );

    expect(payload, {
      'fromStatus': 'Pending',
      'toStatus': 'In Progress',
      'changedBy': 'admin-uid-1',
      'changedByName': 'HQ Officer',
      'note': 'Dispatched patrol unit',
      'evidenceURL': '',
      'timestamp': 'server-ts',
    });
  });

  testWidgets('AdminAuditControlsCard selects status, enters note, and saves at 320px',
      (WidgetTester tester) async {
    String? savedStatus;
    String? savedNote;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: AdminAuditControlsCard(
                currentStatus: 'Pending',
                isSaving: false,
                onSave: (status, note) async {
                  savedStatus = status;
                  savedNote = note;
                  return true;
                },
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('In Progress'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Patrol dispatched');
    await tester.tap(find.text('Save Status & Log Audit'));
    await tester.pump();

    expect(savedStatus, 'In Progress');
    expect(savedNote, 'Patrol dispatched');
    expect(find.text('Patrol dispatched'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminAuditControlsCard preserves audit note when save fails',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AdminAuditControlsCard(
            currentStatus: 'Pending',
            isSaving: false,
            onSave: (status, note) async => false,
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Keep this note on error');
    await tester.tap(find.text('Save Status & Log Audit'));
    await tester.pump();

    expect(find.text('Keep this note on error'), findsOneWidget);
  });

  testWidgets('AdminArchiveTab searches, filters, and fits at 320px width',
      (WidgetTester tester) async {
    final now = DateTime.now();
    final reports = [
      AdminReportItem(
        docId: 'd1',
        reportId: 'ILL0001',
        type: 'Illegal Racing',
        description: 'Convoy near gate',
        location: 'Gelugor Highway',
        status: 'Pending',
        timestamp: now.subtract(const Duration(hours: 2)),
        hasServerTime: true,
        username: 'Ali',
        userId: 'uid-1',
      ),
      AdminReportItem(
        docId: 'd2',
        reportId: 'ACC0002',
        type: 'Accident',
        description: 'Minor collision',
        location: 'Bayan Lepas',
        status: 'Solved',
        timestamp: now.subtract(const Duration(hours: 30)),
        hasServerTime: true,
        username: 'Bala',
        userId: 'uid-2',
      ),
    ];

    AdminReportItem? inspected;
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AdminArchiveTab(
            reports: reports,
            onInspect: (item) => inspected = item,
          ),
        ),
      ),
    );

    expect(find.text('ILL0001'), findsOneWidget);
    expect(find.text('ACC0002'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Bayan');
    await tester.pump();

    expect(find.text('ILL0001'), findsNothing);
    expect(find.text('ACC0002'), findsOneWidget);

    await tester.tap(find.text('ACC0002'));
    await tester.pump();
    expect(inspected?.docId, 'd2');
    expect(tester.takeException(), isNull);
  });

  testWidgets('extractReportImageUrl and ReportImagePreview handle empty, invalid, and HTTP URLs',
      (WidgetTester tester) async {
    expect(extractReportImageUrl({'imageURL': ' https://a.test/1.jpg '}), 'https://a.test/1.jpg');
    expect(extractReportImageUrl({'imageURL': '', 'ImageURL': 'https://a.test/2.jpg'}), 'https://a.test/2.jpg');
    expect(extractReportImageUrl({'Details': 'No photo'}), '');

    expect(ReportImagePreview.isValidHttpUrl('https://example.com/a.jpg'), isTrue);
    expect(ReportImagePreview.isValidHttpUrl('test'), isFalse);
    expect(ReportImagePreview.isValidHttpUrl(''), isFalse);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: AlertDialog(
            content: SizedBox(
              width: 320,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ReportImagePreview(url: 'invalid-url', height: 150),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Unable to load image preview.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('parseCommentEntries, buildCommentPayload, anonymous civilian labels, and grouping work', () {
    final civilianPayload = buildCommentPayload(
      '  Spotted near gate  ',
      imageURL: ' https://example.com/pic.jpg ',
      userId: 'u1',
      username: 'Ali',
      role: 'user',
      timestamp: 'ts',
    );
    expect(civilianPayload, {
      'imageURL': 'https://example.com/pic.jpg',
      'text': 'Spotted near gate',
      'timestamp': 'ts',
      'userId': 'u1',
      'role': 'user',
      'username': 'Civilian',
    });

    final policePayload = buildCommentPayload(
      'Unit dispatched',
      userId: 'p1',
      username: 'Sgt. Amir',
      role: 'police',
      timestamp: 'ts',
    );
    expect(policePayload['username'], 'Sgt. Amir');
    expect(policePayload['role'], 'police');

    final entries = parseCommentEntries([
      {
        'text': 'First from Ali',
        'imageURL': 'https://example.com/1.jpg',
        'userId': 'u1',
        'username': 'Ali',
        'role': 'user',
      },
      {
        'text': 'Second from Ali',
        'imageURL': '',
        'userId': 'u1',
        'username': 'Ali',
        'role': 'user',
      },
      {
        'text': 'Reply from Bala',
        'ImageURL': 'https://example.com/2.jpg',
        'userId': 'u2',
        'username': 'Bala',
        'role': 'user',
      },
      {
        'text': 'Patrol on scene',
        'imageURL': '',
        'userId': 'p1',
        'username': 'Sgt. Amir',
        'role': 'police',
      },
      {
        'text': 'Ali again',
        'imageURL': '',
        'userId': 'u1',
        'username': 'Ali',
        'role': 'user',
      },
    ]);

    expect(entries.length, 5);
    expect(entries[0].imageUrl, 'https://example.com/1.jpg');
    expect(entries[2].imageUrl, 'https://example.com/2.jpg');
    expect(isCurrentUserComment(entries[0], 'u1'), isTrue);
    expect(isCurrentUserComment(entries[2], 'u1'), isFalse);

    expect(resolveCommentDisplayName(entries[0], isMine: true), 'You');
    expect(resolveCommentDisplayName(entries[2], isMine: false), 'Civilian');
    expect(resolveCommentDisplayName(entries[3], isMine: false), 'Sgt. Amir');

    expect(shouldShowCommentProfile(entries, 0), isTrue);
    expect(shouldShowCommentProfile(entries, 1), isFalse);
    expect(shouldShowCommentProfile(entries, 2), isTrue);
    expect(shouldShowCommentProfile(entries, 3), isTrue);
    expect(shouldShowCommentProfile(entries, 4), isTrue);
  });

  testWidgets('CommentMessageTile aligns current user right, anonymizes civilians, shows police username, and renders image preview at 320px',
      (WidgetTester tester) async {
    const currentUid = 'u1';
    final entries = [
      const CommentEntry(text: 'First from Ali', userId: 'u1', username: 'Ali', role: 'user'),
      const CommentEntry(text: 'Second from Ali', userId: 'u1', username: 'Ali', role: 'user'),
      const CommentEntry(
        text: 'Reply from Bala',
        imageUrl: 'invalid-photo-url',
        userId: 'u2',
        username: 'Bala',
        role: 'user',
      ),
      const CommentEntry(
        text: 'Roadblock active',
        userId: 'p1',
        username: 'Sgt. Amir',
        role: 'police',
      ),
      const CommentEntry(text: 'Third from Ali', userId: 'u1', username: 'Ali', role: 'user'),
    ];

    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: entries.length,
            itemBuilder: (context, index) => CommentMessageTile(
              entry: entries[index],
              isMine: isCurrentUserComment(entries[index], currentUid),
              showProfile: shouldShowCommentProfile(entries, index),
            ),
          ),
        ),
      ),
    );

    // 5 comments (u1, u1, u2, p1, u1) should render 4 avatars & keep civilian names hidden.
    expect(find.byType(CircleAvatar), findsNWidgets(4));
    expect(find.text('You'), findsNWidgets(2));
    expect(find.text('Civilian'), findsOneWidget);
    expect(find.text('Sgt. Amir'), findsOneWidget);
    expect(find.text('Ali'), findsNothing);
    expect(find.text('Bala'), findsNothing);
    expect(find.text('Unable to load image preview.'), findsOneWidget);

    // First avatar (current user u1) sits on the right side of its message text.
    final firstAvatarCenter = tester.getCenter(find.byType(CircleAvatar).at(0));
    final firstTextCenter = tester.getCenter(find.text('First from Ali'));
    expect(firstAvatarCenter.dx, greaterThan(firstTextCenter.dx));

    // Other civilian (u2) sits on the left side.
    final civilianAvatarCenter = tester.getCenter(find.byType(CircleAvatar).at(1));
    final civilianTextCenter = tester.getCenter(find.text('Reply from Bala'));
    expect(civilianAvatarCenter.dx, lessThan(civilianTextCenter.dx));

    // Police (p1) sits on the left side with police badge icon.
    expect(find.byIcon(Icons.local_police_outlined), findsOneWidget);

    // Returning u1 avatar sits on the right side again.
    final thirdAvatarCenter = tester.getCenter(find.byType(CircleAvatar).at(3));
    final thirdTextCenter = tester.getCenter(find.text('Third from Ali'));
    expect(thirdAvatarCenter.dx, greaterThan(thirdTextCenter.dx));

    expect(tester.takeException(), isNull);
  });

  test('parseDevUserPresets parses presets JSON and handles invalid JSON', () {
    final presets = parseDevUserPresets('''
      {
        "presets": [
          {
            "id": "civilian_1",
            "label": "Civilian 1",
            "roleLabel": "Civilian",
            "email": "civ1@test.com",
            "password": "secret"
          },
          {
            "id": "police",
            "label": "Police Officer",
            "roleLabel": "Police",
            "email": "",
            "password": ""
          }
        ]
      }
    ''');

    expect(presets.length, 2);
    expect(presets[0].hasCredentials, isTrue);
    expect(presets[1].hasCredentials, isFalse);

    final fallback = parseDevUserPresets('{not valid json');
    expect(fallback.length, 4);
    expect(fallback.map((e) => e.label), [
      'Civilian 1',
      'Civilian 2',
      'Police Officer',
      'Admin HQ',
    ]);
  });

  testWidgets('DevUserSwitcherOverlay toggles visibility, opens dropdown on right, and triggers preset switch at 320px',
      (WidgetTester tester) async {
    final navKey = GlobalKey<NavigatorState>();
    DevUserPreset? picked;
    var signedOut = false;

    const testPresets = [
      DevUserPreset(
        id: 'civilian_1',
        label: 'Civilian 1',
        roleLabel: 'Civilian',
        email: 'civ1@test.com',
        password: 'pass',
      ),
      DevUserPreset(
        id: 'civilian_2',
        label: 'Civilian 2',
        roleLabel: 'Civilian',
        email: 'civ2@test.com',
        password: 'pass',
      ),
      DevUserPreset(
        id: 'police',
        label: 'Police Officer',
        roleLabel: 'Police',
        email: 'pol@test.com',
        password: 'pass',
      ),
      DevUserPreset(
        id: 'admin',
        label: 'Admin HQ',
        roleLabel: 'Admin',
        email: 'admin@test.com',
        password: 'pass',
      ),
    ];

    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Disabled state hides the dev switcher completely.
    await tester.pumpWidget(
      MaterialApp(
        home: DevUserSwitcherOverlay(
          enabled: false,
          navigatorKey: navKey,
          initialPresets: testPresets,
          currentEmailOverride: 'civ1@test.com',
          child: const Scaffold(body: Center(child: Text('Body'))),
        ),
      ),
    );
    expect(find.text('DEV'), findsNothing);
    expect(find.text('Body'), findsOneWidget);

    // Enabled state shows the right-aligned trigger pill and dropdown options.
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        theme: AppTheme.light(),
        home: DevUserSwitcherOverlay(
          enabled: true,
          navigatorKey: navKey,
          initialPresets: testPresets,
          currentEmailOverride: 'civ1@test.com',
          onSelectPreset: (preset) async => picked = preset,
          onSignOut: () async => signedOut = true,
          child: const Scaffold(body: Center(child: Text('Body'))),
        ),
      ),
    );

    expect(find.text('DEV'), findsOneWidget);
    expect(find.text('Civilian 1'), findsOneWidget);
    expect(
      tester.getCenter(find.byIcon(Icons.keyboard_arrow_down_rounded)).dx,
      greaterThan(260),
    );

    await tester.tap(find.text('DEV'));
    await tester.pump();

    expect(find.text('Quick Switch Account'), findsOneWidget);
    expect(find.text('Civilian 2'), findsOneWidget);
    expect(find.text('Police Officer'), findsOneWidget);
    expect(find.text('Admin HQ'), findsOneWidget);

    await tester.tap(find.text('Police Officer'));
    await tester.pump();
    expect(picked?.id, 'police');

    // Re-open and test Sign Out option.
    await tester.tap(find.text('DEV'));
    await tester.pump();
    await tester.tap(find.text('Sign Out'));
    await tester.pump();
    expect(signedOut, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('LiveReportsView filters Pending, In Progress, Resolved, Unresolved and enforces 24h cutoff at 320px',
      (WidgetTester tester) async {
    final now = DateTime(2026, 12, 12, 12, 0);
    final reports = [
      AdminReportItem(
        docId: 'r1',
        reportId: 'ILL0001',
        type: 'Illegal Racing',
        description: 'Active pending case',
        location: 'Jelutong',
        status: 'Pending',
        timestamp: now.subtract(const Duration(hours: 2)),
        hasServerTime: true,
      ),
      AdminReportItem(
        docId: 'r2',
        reportId: 'GAT0002',
        type: 'Gathering',
        description: 'Police en route',
        location: 'Gelugor',
        status: 'In Progress',
        timestamp: now.subtract(const Duration(hours: 4)),
        hasServerTime: true,
      ),
      AdminReportItem(
        docId: 'r3',
        reportId: 'ACC0003',
        type: 'Accident',
        description: 'Cleared scene',
        location: 'Bayan Baru',
        status: 'Resolved',
        timestamp: now.subtract(const Duration(hours: 6)),
        hasServerTime: true,
      ),
      AdminReportItem(
        docId: 'r4',
        reportId: 'OTH0004',
        type: 'Other',
        description: 'Dispersed before arrival',
        location: 'Gurney',
        status: 'Unresolved',
        timestamp: now.subtract(const Duration(hours: 8)),
        hasServerTime: true,
      ),
      AdminReportItem(
        docId: 'r5',
        reportId: 'ILL0099',
        type: 'Illegal Racing',
        description: 'Older than 24h hidden case',
        location: 'Old Spot',
        status: 'Pending',
        timestamp: now.subtract(const Duration(hours: 25)),
        hasServerTime: true,
      ),
    ];

    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: LiveReportsView(
            reports: reports,
            nowOverride: now,
          ),
        ),
      ),
    );

    expect(find.text('Showing cases within the last 24h only'), findsOneWidget);
    expect(find.text('All (4)'), findsOneWidget);
    expect(find.text('Pending (1)'), findsOneWidget);
    expect(find.text('In Progress (1)'), findsOneWidget);
    expect(find.text('Resolved (1)'), findsOneWidget);
    expect(find.text('Unresolved (1)'), findsOneWidget);

    // 25h-old case is excluded from Live Reports.
    expect(find.text('ILL0099'), findsNothing);
    expect(find.text('ILL0001'), findsOneWidget);

    await tester.ensureVisible(find.text('In Progress (1)'));
    await tester.tap(find.text('In Progress (1)'));
    await tester.pump();
    expect(find.text('GAT0002'), findsOneWidget);
    expect(find.text('ILL0001'), findsNothing);

    await tester.ensureVisible(find.text('Resolved (1)'));
    await tester.tap(find.text('Resolved (1)'));
    await tester.pump();
    expect(find.text('ACC0003'), findsOneWidget);
    expect(find.text('GAT0002'), findsNothing);

    await tester.ensureVisible(find.text('Unresolved (1)'));
    await tester.tap(find.text('Unresolved (1)'));
    await tester.pump();
    expect(find.text('OTH0004'), findsOneWidget);
    expect(find.text('ACC0003'), findsNothing);

    await tester.ensureVisible(find.text('Pending (1)'));
    await tester.tap(find.text('Pending (1)'));
    await tester.pump();
    expect(find.text('ILL0001'), findsOneWidget);
    expect(find.text('OTH0004'), findsNothing);

    expect(tester.takeException(), isNull);
  });

  testWidgets('ReportImagePreview decodes and renders base64 data image URIs',
      (WidgetTester tester) async {
    const samplePngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a8XQAAAAASUVORK5CYII=';

    expect(ReportImagePreview.tryDecodeDataImage(samplePngDataUri), isNotNull);
    expect(ReportImagePreview.tryDecodeDataImage('not-a-data-uri'), isNull);
    expect(ReportImagePreview.tryDecodeDataImage('data:image/png;base64,'), isNull);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: ReportImagePreview(url: samplePngDataUri, height: 150),
        ),
      ),
    );

    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Unable to load image preview.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ReportImagePreview uses BoxFit.contain by default and opens zoomable viewer on tap',
      (WidgetTester tester) async {
    const samplePngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a8XQAAAAASUVORK5CYII=';

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: ReportImagePreview(url: samplePngDataUri),
        ),
      ),
    );

    final previewImage = tester.widget<Image>(find.byType(Image));
    expect(previewImage.fit, BoxFit.contain);
    expect(find.text('Tap to zoom'), findsOneWidget);

    await tester.tap(find.text('Tap to zoom'));
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('mapDetectionsToViolations maps direct and missing-equipment rules', () {
    expect(
      mapDetectionsToViolations([
        'motorcycle',
        'rider',
        'without-helmet',
        'wheelie',
        'superman-stunt',
        'gathering',
      ]),
      [
        'No Helmet',
        'Wheelie',
        'Superman Stunt',
        'Illegal Gathering',
        'No Side Mirror',
        'No License Plate',
      ],
    );

    expect(
      mapDetectionsToViolations([
        'motorcycle',
        'rider',
        'with-helmet',
        'side-mirror',
        'license-plate',
      ]),
      isEmpty,
    );
  });

  test('AiDetectionService.analyzeImageBytes uses YOLO primary server first',
      () async {
    var geminiCalled = false;
    final mockClient = MockClient((request) async {
      if (request.url.host.contains('generativelanguage.googleapis.com')) {
        geminiCalled = true;
        return http.Response('{}', 500);
      }
      expect(request.url.toString(), 'https://my-yolo.hf.space/analyze');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['imageBase64'], isNotEmpty);
      expect(body['conf'], 0.4);

      return http.Response(
        jsonEncode({
          'violations': ['No Helmet', 'Wheelie'],
          'detections': [
            {'className': 'without-helmet', 'confidence': 0.89},
            {'className': 'wheelie', 'confidence': 0.94},
          ],
          'annotatedImageDataUrl': 'data:image/jpeg;base64,YOLO',
        }),
        200,
      );
    });

    final service = AiDetectionService(
      baseUrl: 'https://my-yolo.hf.space',
      apiKey: 'test-gemini-key',
      annotator: (_, _) async => 'data:image/png;base64,GEMINI',
    );
    final result = await service.analyzeImageBytes(
      Uint8List.fromList([1, 2, 3, 4]),
      conf: 0.4,
      client: mockClient,
    );

    expect(geminiCalled, isFalse);
    expect(result.provider, 'yolo');
    expect(result.violations, ['No Helmet', 'Wheelie']);
    expect(result.detections.length, 2);
    expect(result.annotatedImageDataUrl, 'data:image/jpeg;base64,YOLO');
  });

  test('AiDetectionService.analyzeImageBytes falls back to Gemini when YOLO fails',
      () async {
    final mockClient = MockClient((request) async {
      if (request.url.toString() == 'http://127.0.0.1:8000/analyze') {
        return http.Response('{"error": "offline"}', 503);
      }
      expect(
        request.url.toString(),
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent',
      );
      expect(request.headers['x-goog-api-key'], 'test-gemini-key');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final generationConfig =
          body['generationConfig'] as Map<String, dynamic>;
      expect(generationConfig['responseMimeType'], 'application/json');

      final parts =
          ((body['contents'] as List).first as Map<String, dynamic>)['parts']
              as List;
      final inlineData = (parts[1] as Map<String, dynamic>)['inline_data']
          as Map<String, dynamic>;
      expect(inlineData['mime_type'], 'image/png');
      expect(inlineData['data'], isNotEmpty);

      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': jsonEncode({
                      'detections': [
                        {
                          'className': 'without-helmet',
                          'confidence': 0.89,
                          'box_2d': [100, 150, 400, 450],
                        },
                        {
                          'className': 'wheelie',
                          'confidence': 0.94,
                          'box_2d': [200, 100, 900, 850],
                        },
                        {
                          'className': 'gathering',
                          'confidence': 0.25,
                          'box_2d': [0, 0, 1000, 1000],
                        },
                      ],
                    }),
                  },
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final service = AiDetectionService(
      baseUrl: 'http://127.0.0.1:8000',
      apiKey: 'test-gemini-key',
      annotator: (_, _) async => 'data:image/png;base64,AAAA',
    );
    final result = await service.analyzeImageBytes(
      Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
      conf: 0.4,
      client: mockClient,
    );

    expect(result.provider, 'gemini');
    expect(result.violations, ['No Helmet', 'Wheelie']);
    expect(result.detections.length, 2);
    expect(result.detections.first.className, 'without-helmet');
    expect(result.detections.first.confidence, 0.89);
    expect(result.detections.first.box2d, [100.0, 150.0, 400.0, 450.0]);
    expect(result.annotatedImageDataUrl, 'data:image/png;base64,AAAA');
  });

  test('AiDetectionService.analyzeImageUrl uses YOLO primary and falls back to Gemini on data URIs',
      () async {
    const samplePngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a8XQAAAAASUVORK5CYII=';

    var yoloFail = false;
    final mockClient = MockClient((request) async {
      expect(request.method, 'POST');
      if (request.url.path == '/analyze') {
        if (yoloFail) {
          return http.Response('{"error": "down"}', 503);
        }
        return http.Response(
          jsonEncode({
            'violations': ['Wheelie'],
            'detections': [
              {'className': 'wheelie', 'confidence': 0.9},
            ],
            'annotatedImageDataUrl': samplePngDataUri,
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': jsonEncode({
                      'detections': [
                        {
                          'className': 'motorcycle',
                          'confidence': 0.92,
                          'box_2d': [100, 100, 900, 900],
                        },
                      ],
                    }),
                  },
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final service = AiDetectionService(
      baseUrl: 'http://127.0.0.1:8000',
      apiKey: 'test-gemini-key',
      annotator: (_, _) async => samplePngDataUri,
    );

    final yoloResult = await service.analyzeImageUrl(
      samplePngDataUri,
      client: mockClient,
    );
    expect(yoloResult.provider, 'yolo');
    expect(yoloResult.violations, ['Wheelie']);

    yoloFail = true;
    final fallbackResult = await service.analyzeImageUrl(
      samplePngDataUri,
      client: mockClient,
    );
    expect(fallbackResult.provider, 'gemini');
    expect(fallbackResult.violations, ['No Side Mirror', 'No License Plate']);
    expect(fallbackResult.detections.single.className, 'motorcycle');
  });

  test('parseGeminiConfigJson, assetLoader, and missing fallback key errors work',
      () async {
    final parsed = parseGeminiConfigJson(
      '{"apiKey": "local-key-123", "model": "gemini-2.5-pro"}',
    );
    expect(parsed.apiKey, 'local-key-123');
    expect(parsed.model, 'gemini-2.5-pro');

    final invalid = parseGeminiConfigJson('{bad json');
    expect(invalid.apiKey, '');
    expect(invalid.model, '');

    final mockClient = MockClient((request) async {
      if (request.url.path == '/analyze') {
        return http.Response('{"error": "offline"}', 503);
      }
      expect(
        request.url.toString(),
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-pro:generateContent',
      );
      expect(request.headers['x-goog-api-key'], 'local-key-123');
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': '{"detections": []}'},
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final service = AiDetectionService(
      baseUrl: 'http://127.0.0.1:8000',
      assetLoader: (_) async =>
          '{"apiKey": "local-key-123", "model": "gemini-2.5-pro"}',
      annotator: (_, _) async => '',
    );
    final result = await service.analyzeImageBytes(
      Uint8List.fromList([1, 2, 3, 4]),
      client: mockClient,
    );
    expect(result.provider, 'gemini');
    expect(result.violations, isEmpty);

    final unconfigured = AiDetectionService(
      baseUrl: 'http://127.0.0.1:8000',
      assetLoader: (_) async => throw Exception('asset missing'),
    );
    await expectLater(
      unconfigured.analyzeImageBytes(
        Uint8List.fromList([1, 2, 3, 4]),
        client: mockClient,
      ),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains('Gemini API key not configured'),
        ),
      ),
    );

    final yoloOnly = AiDetectionService(
      baseUrl: 'http://127.0.0.1:8000',
      enableGeminiFallback: false,
      apiKey: 'local-key-123',
    );
    await expectLater(
      yoloOnly.analyzeImageBytes(
        Uint8List.fromList([1, 2, 3, 4]),
        client: mockClient,
      ),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains('offline'),
        ),
      ),
    );
  });

  testWidgets('annotateImageWithBoxes renders a valid PNG data URI with boxes',
      (WidgetTester tester) async {
    final pngBytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a8XQAAAAASUVORK5CYII=',
    );

    final dataUrl = await tester.runAsync(
      () => annotateImageWithBoxes(
        pngBytes,
        const [
          AiDetectionItem(
            className: 'wheelie',
            confidence: 0.91,
            box2d: [100, 100, 900, 900],
          ),
        ],
      ),
    );

    expect(dataUrl, isNotNull);
    expect(dataUrl, startsWith('data:image/png;base64,'));
    expect(ReportImagePreview.tryDecodeDataImage(dataUrl!), isNotNull);
  });

  test('buildXRempitTileLayer omits deprecated OSM subdomains and sets package User-Agent', () {
    final layer = buildXRempitTileLayer();

    expect(layer.urlTemplate, 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
    expect(layer.urlTemplate!.contains('{s}'), isFalse);
    expect(
      layer.tileProvider.headers['User-Agent'],
      'flutter_map (com.example.xrempit)',
    );
  });

  test('AdminReportItem bridges Police lastAction summary fields', () {
    final ts = Timestamp.fromDate(DateTime(2026, 12, 15, 21, 0));
    final item = AdminReportItem.fromMap('doc-police', {
      'ID': 'ILL0010',
      'Type': 'Illegal Racing',
      'Status': 'Resolved',
      'lastActionBy': 'Insp. Johan',
      'lastActionBadge': 'PDRM-1042',
      'lastActionSummary': 'Roadblock cleared 4 motorcycles',
      'lastActionAt': ts,
    });

    expect(item.isSolved, isTrue);
    expect(item.assignedOfficer, isEmpty);
    expect(item.officerNote, 'Roadblock cleared 4 motorcycles');
    expect(item.updatedAt, ts.toDate());
    expect(item.updatedBy, 'Insp. Johan');
  });

  testWidgets('ReportImagePreview updates cached memory bytes when url changes',
      (WidgetTester tester) async {
    const samplePngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a8XQAAAAASUVORK5CYII=';

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: ReportImagePreview(url: samplePngDataUri),
        ),
      ),
    );
    expect(find.byType(Image), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: ReportImagePreview(url: 'invalid-url'),
        ),
      ),
    );
    expect(find.byType(Image), findsNothing);
    expect(find.text('Unable to load image preview.'), findsOneWidget);
  });

  test('ReportMediaService decodes data URIs and builds Firebase Storage paths',
      () {
    const samplePngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a8XQAAAAASUVORK5CYII=';

    expect(ReportMediaService.decodeDataImage(samplePngDataUri), isNotNull);
    expect(
      ReportMediaService.extractMimeTypeFromDataUrl(samplePngDataUri),
      'image/png',
    );
    expect(
      ReportMediaService.buildStoragePath(
        reportId: 'ILL0036',
        kind: 'original',
        mimeType: 'image/jpeg',
        timestampMs: 1700000000000,
      ),
      'reports/ILL0036/original_1700000000000.jpg',
    );
    expect(
      ReportMediaService.buildStoragePath(
        reportId: 'ILL0036',
        kind: 'scanned',
        mimeType: 'image/png',
        timestampMs: 1700000000001,
      ),
      'reports/ILL0036/scanned_1700000000001.png',
    );
    expect(
      ReportImagePreview.isValidHttpUrl('https://firebasestorage.googleapis.com/v0/b/x/o/a.jpg'),
      isTrue,
    );
  });

  testWidgets(
      'AdminHomePage centers three section tabs, searches Live Queue, fits 320px width, and opens profile',
      (WidgetTester tester) async {
    final sampleReports = [
      AdminReportItem(
        docId: 'r1',
        reportId: 'ILL0001',
        type: 'Illegal Racing',
        description: 'Convoy spotted',
        location: 'Gelugor',
        status: 'Pending',
        timestamp: DateTime(2026, 12, 16, 1, 0),
        hasServerTime: true,
        username: 'Ali',
        imageURL:
            'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a8XQAAAAASUVORK5CYII=',
      ),
      AdminReportItem(
        docId: 'r2',
        reportId: 'GAT0002',
        type: 'Gathering',
        description: 'Loud exhaust meet',
        location: 'Bayan Lepas',
        status: 'In Progress',
        timestamp: DateTime(2026, 12, 16, 1, 15),
        hasServerTime: true,
        username: 'Bala',
      ),
    ];

    // Wide desktop width: HQ Map tab should sit centered horizontally.
    tester.view.physicalSize = const Size(1024, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: AdminHomePage(
          reportsStream: Stream.value(sampleReports),
          profileScreen: const Scaffold(body: Center(child: Text('PROFILE_STUB'))),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tabBar = tester.widget<TabBar>(find.byType(TabBar));
    expect(tabBar.tabAlignment, TabAlignment.center);
    expect(find.text('Live Queue'), findsOneWidget);
    expect(find.text('HQ Map'), findsOneWidget);
    expect(find.text('Record Archive'), findsOneWidget);
    expect(find.text('Analytics'), findsOneWidget);
    expect(find.text('Current Active (2)'), findsOneWidget);
    expect(find.text('Comments'), findsNothing);

    final tabsMidX = (tester.getCenter(find.text('Live Queue')).dx +
            tester.getCenter(find.text('Analytics')).dx) /
        2;
    expect(tabsMidX, greaterThan(450));
    expect(tabsMidX, lessThan(574));

    expect(find.byType(ReportImagePreview), findsOneWidget);
    final previewCenter = tester.getCenter(find.byType(ReportImagePreview));
    final idCenter = tester.getCenter(find.text('ILL0001'));
    expect(previewCenter.dx, greaterThan(idCenter.dx));

    // Search Live Queue by location, verify unmatched query message, and clear.
    expect(find.text('ILL0001'), findsOneWidget);
    expect(find.text('GAT0002'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Gelugor');
    await tester.pumpAndSettle();
    expect(find.text('ILL0001'), findsOneWidget);
    expect(find.text('GAT0002'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Nonexistent');
    await tester.pumpAndSettle();
    expect(find.text('No reports match "Nonexistent"'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('GAT0002'), findsOneWidget);

    // Tap Profile button and verify navigation.
    await tester.tap(find.byIcon(Icons.account_circle_outlined));
    await tester.pumpAndSettle();
    expect(find.text('PROFILE_STUB'), findsOneWidget);

    // Pop back cleanly before testing 320px narrow mobile width.
    Navigator.of(tester.element(find.text('PROFILE_STUB'))).pop();
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(320, 720);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'ReportSubmissionDialog renders submitted image preview cleanly at 320px',
      (WidgetTester tester) async {
    final samplePngBytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a8XQAAAAASUVORK5CYII=',
    );

    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ReportSubmissionDialog(
            title: 'Report Submitted',
            message: 'Sighting ILL0032 has been logged.',
            previewBytes: samplePngBytes,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Report Submitted'), findsOneWidget);
    expect(find.text('Sighting ILL0032 has been logged.'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'ReportBlock and CommentCaseHeader show right-side image preview cleanly at 320px',
      (WidgetTester tester) async {
    const samplePngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a8XQAAAAASUVORK5CYII=';

    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                CommentCaseHeader(
                  reportId: 'ILL0033',
                  title: 'Illegal Racing',
                  status: 'Pending',
                  location: 'Gelugor Highway',
                  description: 'Racing convoy near toll',
                  reportedAt: '2026-12-16 · 03:00',
                  imageUrl: samplePngDataUri,
                ),
                ReportBlock(
                  reportId: 'ILL0034',
                  title: 'Gathering',
                  description: 'Motorbikes blocking lane',
                  date: '2026-12-16',
                  status: 'In Progress',
                  location: 'Bayan Baru',
                  time: '03:15:00',
                  type: 'Gathering',
                  imageUrl: samplePngDataUri,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ReportImagePreview), findsNWidgets(2));
    final headerPreviewCenter =
        tester.getCenter(find.byType(ReportImagePreview).first);
    final headerIdCenter = tester.getCenter(find.text('ILL0033'));
    expect(headerPreviewCenter.dx, greaterThan(headerIdCenter.dx));

    final cardPreviewCenter =
        tester.getCenter(find.byType(ReportImagePreview).last);
    final cardIdCenter = tester.getCenter(find.text('ILL0034'));
    expect(cardPreviewCenter.dx, greaterThan(cardIdCenter.dx));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'ProximityAlertDialog dismisses via Acknowledge button and 3s auto-close countdown',
      (WidgetTester tester) async {
    const hotspot = NearbyHotspot(
      docId: 'doc-1',
      reportId: 'GAT0035',
      type: 'Gathering',
      details: 'jump',
      locationName: 'Gelugor',
      status: 'Pending',
      coordinates: LatLng(5.3542, 100.3008),
      distanceKm: 0.71,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  ProximityAlertDialog.show(
                    context: context,
                    newlyEnteredHotspots: const [hotspot],
                    onLocateNearest: () {},
                  );
                },
                child: const Text('Trigger Alert'),
              ),
            ),
          ),
        ),
      ),
    );

    // 1. Manual Acknowledge dismisses immediately at 1s countdown state.
    await tester.tap(find.text('Trigger Alert'));
    await tester.pump();
    expect(find.text('PROXIMITY SAFETY ALERT'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Acknowledge (1s)'), findsOneWidget);
    await tester.tap(find.text('Acknowledge (1s)'));
    await tester.pumpAndSettle();
    expect(find.text('PROXIMITY SAFETY ALERT'), findsNothing);

    // 2. Re-open and verify automatic 3s countdown closes dialog cleanly.
    await tester.tap(find.text('Trigger Alert'));
    await tester.pump();
    expect(find.text('PROXIMITY SAFETY ALERT'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('PROXIMITY SAFETY ALERT'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DevUserSwitcherOverlay controls Simulate GPS dev mode visibility',
      (WidgetTester tester) async {
    final navKey = GlobalKey<NavigatorState>();
    bool? resolvedFlag;

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        home: DevUserSwitcherOverlay(
          enabled: false,
          simulateGpsEnabled: false,
          navigatorKey: navKey,
          child: Builder(
            builder: (context) {
              resolvedFlag = DevUserSwitcherOverlay.isSimulateGpsEnabled(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    expect(resolvedFlag, isFalse);

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        home: DevUserSwitcherOverlay(
          enabled: true,
          simulateGpsEnabled: true,
          navigatorKey: navKey,
          initialPresets: const [],
          currentEmailOverride: 'civ1@test.com',
          child: Builder(
            builder: (context) {
              resolvedFlag = DevUserSwitcherOverlay.isSimulateGpsEnabled(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    expect(resolvedFlag, isTrue);
  });

  testWidgets(
      'devModeEnabled toggles DevUserSwitcherOverlay and Simulate GPS on and off dynamically',
      (WidgetTester tester) async {
    devModeEnabled.value = false;
    addTearDown(() => devModeEnabled.value = false);

    final navKey = GlobalKey<NavigatorState>();
    bool? simFlag;
    bool? availableFlag;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ValueListenableBuilder<bool>(
          valueListenable: devModeEnabled,
          builder: (context, isOn, _) {
            return DevUserSwitcherOverlay(
              enabled: isOn,
              simulateGpsEnabled: isOn,
              devModeAvailable: true,
              navigatorKey: navKey,
              initialPresets: defaultDevUserPresets,
              currentEmailOverride: 'admin@gmail.com',
              child: Builder(
                builder: (innerContext) {
                  availableFlag =
                      DevUserSwitcherOverlay.isDevModeAvailable(innerContext);
                  simFlag =
                      DevUserSwitcherOverlay.isSimulateGpsEnabled(innerContext);
                  return const Scaffold(body: Text('BODY'));
                },
              ),
            );
          },
        ),
      ),
    );

    expect(availableFlag, isTrue);
    expect(simFlag, isFalse);
    expect(find.text('DEV'), findsNothing);

    devModeEnabled.value = true;
    await tester.pumpAndSettle();

    expect(simFlag, isTrue);
    expect(find.text('DEV'), findsOneWidget);

    devModeEnabled.value = false;
    await tester.pumpAndSettle();

    expect(simFlag, isFalse);
    expect(find.text('DEV'), findsNothing);
  });

  test('AiDetectionService detects image MIME type and ReportMediaService uploads to Storage',
      () async {
    final pngBytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a8XQAAAAASUVORK5CYII=',
    );
    final jpgBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);

    final pngDataUrl = AiDetectionService.encodeBytesAsDataUrl(pngBytes);
    final jpgDataUrl = AiDetectionService.encodeBytesAsDataUrl(jpgBytes);

    expect(pngDataUrl, startsWith('data:image/png;base64,'));
    expect(jpgDataUrl, startsWith('data:image/jpeg;base64,'));

    String? uploadedPath;
    String? uploadedMime;
    final mediaService = ReportMediaService(
      uploader: (bytes, {required path, required contentType}) async {
        uploadedPath = path;
        uploadedMime = contentType;
        return 'https://firebasestorage.googleapis.com/v0/b/cat304/o/test.png';
      },
    );

    final downloadUrl = await mediaService.storeImageDataUrl(
      pngDataUrl,
      reportId: 'ILL0036',
      kind: 'scanned',
    );
    expect(
      downloadUrl,
      'https://firebasestorage.googleapis.com/v0/b/cat304/o/test.png',
    );
    expect(uploadedPath, startsWith('reports/ILL0036/scanned_'));
    expect(uploadedPath, endsWith('.png'));
    expect(uploadedMime, 'image/png');
  });

  testWidgets(
      'LaunchSplashGate plays once with app_icon.png, matches dark theme, finishes cleanly, and does not replay on rebuild',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.dark,
        home: const LaunchSplashGate(
          child: Scaffold(body: Center(child: Text('HOME_READY'))),
        ),
      ),
    );

    // Allow post-frame precache callback to start the 1800ms animation
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Logo & tagline visible during launch while child mounts underneath
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Road Safety Reporting & Dispatch'), findsOneWidget);
    expect(find.text('HOME_READY'), findsOneWidget);

    final splashBg = tester.widget<ColoredBox>(
      find.descendant(
        of: find.byType(LaunchSplashGate),
        matching: find.byType(ColoredBox),
      ).first,
    );
    expect(splashBg.color, AppTheme.dark().scaffoldBackgroundColor);

    // Finish the 1800ms launch animation
    await tester.pump(const Duration(milliseconds: 1900));
    await tester.pump();

    expect(find.text('Road Safety Reporting & Dispatch'), findsNothing);
    expect(find.text('HOME_READY'), findsOneWidget);

    // Rebuilding with Light theme must NOT replay the launch splash
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.light,
        home: const LaunchSplashGate(
          child: Scaffold(body: Center(child: Text('HOME_READY'))),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Road Safety Reporting & Dispatch'), findsNothing);
    expect(find.text('HOME_READY'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'HotspotDetailSheet puts case ID beside title, shows N/A without lat/lng, and hides Google Maps for (0,0)',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: HotspotDetailSheet(
            reportId: 'GAT0038',
            type: 'Gathering',
            details: 'Loud exhausts',
            locationName: '',
            status: 'In Progress',
            coordinates: LatLng(0, 0),
            distanceKm: 0.5,
          ),
        ),
      ),
    );

    expect(find.text('GAT0038'), findsOneWidget);
    expect(find.text('N/A'), findsOneWidget);
    expect(find.textContaining('Pinned Hotspot'), findsNothing);
    expect(find.textContaining('#GAT0038'), findsNothing);
    expect(find.text('Google Maps'), findsNothing);
    expect(
      tester.getCenter(find.text('GAT0038')).dy,
      closeTo(tester.getCenter(find.text('Gathering')).dy, 6.0),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: HotspotDetailSheet(
            reportId: 'GAT0039',
            type: 'Gathering',
            details: '',
            locationName: 'USM Main Gate',
            status: 'Pending',
            coordinates: LatLng(5.3542, 100.3008),
            distanceKm: 1.2,
          ),
        ),
      ),
    );

    expect(find.text('USM Main Gate'), findsOneWidget);
    expect(find.textContaining('5.3542'), findsNothing);
    expect(find.text('Google Maps'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ReportScreen requires a photo and active GPS location',
      (WidgetTester tester) async {
    expect(validateReportSubmission(imageBytes: null), isNotNull);
    expect(validateReportSubmission(imageBytes: Uint8List(0)), isNotNull);
    expect(
      validateReportSubmission(imageBytes: Uint8List.fromList([1, 2, 3])),
      isNull,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ReportScreen(
          currentUserIdOverride: 'uid-test',
          locationFetcher: () async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Missing photo must be blocked with Photo Required dialog
    await tester.ensureVisible(find.text('Submit Report'));
    await tester.tap(find.text('Submit Report'));
    await tester.pumpAndSettle();
    expect(find.text('Photo Required'), findsOneWidget);

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
