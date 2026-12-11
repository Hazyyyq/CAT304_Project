import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:xrempit/Admins/admin_archive_tab.dart';
import 'package:xrempit/Admins/admin_case_detail.dart';
import 'package:xrempit/Components/button_mng.dart';
import 'package:xrempit/Components/profile_block.dart';
import 'package:xrempit/Components/report_block.dart';
import 'package:xrempit/Components/status_pill.dart';
import 'package:xrempit/Components/text_file_mng.dart';
import 'package:xrempit/Components/xrempit_logo.dart';
import 'package:xrempit/Pages/heatmap_screen.dart';
import 'package:xrempit/Pages/login_screen.dart';
import 'package:xrempit/Pages/report_screen.dart';
import 'package:xrempit/Services/admin_audit_service.dart';
import 'package:xrempit/Services/fetch_report_service.dart';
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

  test('reportPriorityRank orders Pending, In Progress, Unresolved, Solved', () {
    expect(reportPriorityRank('Pending'), 0);
    expect(reportPriorityRank('In Progress'), 1);
    expect(reportPriorityRank('Unresolved'), 2);
    expect(reportPriorityRank('Solved'), 3);
  });

  testWidgets('AppTheme provides Light, Dark, and fallback status colors',
      (WidgetTester tester) async {
    final light = AppTheme.light();
    final dark = AppTheme.dark();

    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.colorScheme.primary, const Color(0xFFDC2626));
    expect(dark.colorScheme.primary, const Color(0xFFEF4444));
    expect(light.extension<XRempitStatusColors>(), isNotNull);
    expect(dark.extension<XRempitStatusColors>(), isNotNull);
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
    expect(fallbackColors.unresolved, const Color(0xFFEA580C));
    expect(fallbackColors.solved, const Color(0xFF059669));
  });

  testWidgets('StatusPill renders IN PROGRESS and UNRESOLVED labels',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              StatusPill(status: 'In Progress'),
              StatusPill(status: 'Unresolved'),
            ],
          ),
        ),
      ),
    );

    expect(find.text('IN PROGRESS'), findsOneWidget);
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
    expect(matchesReportFilter('Solved', 'Solved', 'Other'), isTrue);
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

  test('shouldDisplayPublicMapMarker hides >=24h reports and non-Pending docs', () {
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
        'Status': 'Pending',
        'GeoPoint': point,
      }, now: now),
      isTrue,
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
  });

  test('adminAuditStatuses and buildAuditLogPayload produce expected schema', () {
    expect(
      adminAuditStatuses,
      const ['Pending', 'In Progress', 'Solved', 'Unresolved'],
    );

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
}
