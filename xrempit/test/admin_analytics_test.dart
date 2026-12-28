import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xrempit/Admins/admin_analytics_tab.dart';
import 'package:xrempit/Admins/admin_analytics_utils.dart';
import 'package:xrempit/Services/admin_audit_service.dart';
import 'package:xrempit/Services/csv_export_service.dart';
import 'package:xrempit/Services/fetch_report_service.dart';
import 'package:xrempit/Theme/app_theme.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 28, 12, 0);

  List<AdminReportItem> buildSampleReports() {
    return [
      AdminReportItem(
        docId: 'r1',
        reportId: 'ILL0001',
        type: 'Illegal Racing',
        description: 'Fast convoy, loud pipes',
        location: 'IMGStorageTest',
        status: 'Pending',
        timestamp: DateTime(2026, 12, 28, 1, 30),
        hasServerTime: true,
        geoPoint: const GeoPoint(5.3542, 100.3008),
        username: 'Ali',
      ),
      AdminReportItem(
        docId: 'r2',
        reportId: 'GAT0002',
        type: 'Gathering',
        description: 'Group parked at corner',
        location: '',
        status: 'In Progress',
        timestamp: DateTime(2026, 12, 27, 22, 15),
        hasServerTime: true,
        geoPoint: const GeoPoint(5.3580, 100.2995),
        username: 'Bala',
        assignedOfficerUid: 'off-1',
        assignedOfficerName: 'Insp. Johan',
        assignedOfficerBadge: 'PDRM-101',
        assignedOfficer: 'Insp. Johan (PDRM-101)',
      ),
      AdminReportItem(
        docId: 'r3',
        reportId: 'ACC0003',
        type: 'Accident',
        description: 'Skid near junction',
        location: '',
        status: 'Resolved',
        timestamp: DateTime(2026, 12, 25, 22, 0),
        hasServerTime: true,
        geoPoint: const GeoPoint(5.3574, 100.2952),
        username: 'Chong',
        assignedOfficerUid: 'off-1',
        assignedOfficerName: 'Insp. Johan',
        assignedOfficerBadge: 'PDRM-101',
        assignedOfficer: 'Insp. Johan (PDRM-101)',
        updatedAt: DateTime(2026, 12, 26, 0, 0),
      ),
      AdminReportItem(
        docId: 'r4',
        reportId: 'OTH0004',
        type: 'Other',
        description: 'Legacy solved record',
        location: 'Bayan Lepas',
        status: 'Solved',
        timestamp: DateTime(2026, 12, 20, 21, 30),
        hasServerTime: true,
        geoPoint: const GeoPoint(5.2950, 100.2650),
        username: 'Dana',
        assignedOfficerUid: 'off-2',
        assignedOfficerName: 'Sgt. Aina',
        assignedOfficerBadge: 'PDRM-202',
        assignedOfficer: 'Sgt. Aina (PDRM-202)',
        updatedAt: DateTime(2026, 12, 21, 1, 30),
      ),
      AdminReportItem(
        docId: 'r5',
        reportId: 'ILL0005',
        type: 'Illegal Racing',
        description: 'Dispersed before arrival',
        location: 'Jelutong',
        status: 'Unresolved',
        timestamp: DateTime(2026, 12, 26, 23, 0),
        hasServerTime: true,
        geoPoint: const GeoPoint(5.3895, 100.3168),
        username: 'Ehsan',
        updatedAt: DateTime(2026, 12, 27, 0, 30),
      ),
    ];
  }

  group('computeAdminAnalytics math & weekly 3km hotspots', () {
    test('handles 0 cases cleanly without division by zero', () {
      final summary = computeAdminAnalytics(
        const [],
        const AdminAnalyticsFilter(),
        now: fixedNow,
      );

      expect(summary.total, 0);
      expect(summary.pending, 0);
      expect(summary.inProgress, 0);
      expect(summary.resolved, 0);
      expect(summary.unresolved, 0);
      expect(summary.unassignedCount, 0);
      expect(summary.resolutionRate, 0.0);
      expect(summary.avgResolutionDuration, isNull);
      expect(formatAnalyticsDuration(summary.avgResolutionDuration), 'N/A');
      expect(summary.officerWorkload, isEmpty);
      expect(summary.weeklyHotspots, isEmpty);
    });

    test(
        'normalizes legacy Solved into Resolved, excludes unassigned from officer workload, and clusters 3km weekly hotspots',
        () {
      final summary = computeAdminAnalytics(
        buildSampleReports(),
        const AdminAnalyticsFilter(),
        now: fixedNow,
      );

      expect(summary.total, 5);
      expect(summary.pending, 1);
      expect(summary.inProgress, 1);
      expect(summary.resolved, 2);
      expect(summary.unresolved, 1);
      expect(
        summary.pending +
            summary.inProgress +
            summary.resolved +
            summary.unresolved,
        summary.total,
      );
      expect(summary.unassignedCount, 2);
      expect(summary.resolutionRate, closeTo(40.0, 0.01));

      // Average of 2h (r3) and 4h (r4) = 3h
      expect(summary.resolvedWithTimingCount, 2);
      expect(summary.avgResolutionDuration, const Duration(hours: 3));

      // Officer workload excludes unassigned cases, merges renamed officer by UID, and includes idle officers
      final withRegistered = computeAdminAnalytics(
        buildSampleReports(),
        const AdminAnalyticsFilter(),
        registeredOfficers: const [
          RegisteredOfficer(
            uid: 'off-1',
            name: 'Police 1',
            badgeNumber: 'PDRM-101',
          ),
          RegisteredOfficer(
            uid: 'off-2',
            name: 'Sgt. Aina',
            badgeNumber: 'PDRM-202',
          ),
          RegisteredOfficer(
            uid: 'off-3',
            name: 'Kpl. Farid',
            badgeNumber: 'PDRM-303',
          ),
        ],
        now: fixedNow,
      );
      expect(withRegistered.availableOfficers, contains('Police 1 (PDRM-101)'));
      expect(
        withRegistered.availableOfficers,
        isNot(contains('Insp. Johan (PDRM-101)')),
      );
      expect(withRegistered.availableOfficers, contains('Kpl. Farid (PDRM-303)'));
      final renamedRow = withRegistered.officerWorkload.firstWhere(
        (r) => r.officerLabel == 'Police 1 (PDRM-101)',
      );
      expect(renamedRow.total, 2);
      final idleRow = withRegistered.officerWorkload.firstWhere(
        (r) => r.officerLabel == 'Kpl. Farid (PDRM-303)',
      );
      expect(idleRow.total, 0);
      expect(
        summary.officerWorkload.any((r) => r.officerLabel == 'Unassigned'),
        isFalse,
      );

      // Weekly 3km hotspot: r1, r2, r3 are all within 3km near Gelugor/USM in last 7 days (>=3 pins),
      // while Jelutong (1 pin) does not qualify and Bayan Lepas (8 days old) is outside the weekly window.
      expect(summary.weeklyHotspots.length, 1);
      expect(summary.weeklyHotspots.first.areaName, 'Gelugor / USM');
      expect(summary.weeklyHotspots.first.sightingCount, 3);
    });

    test(
        'trend stays consistent on selected timeline and tracks incoming, resolved, and unresolved',
        () {
      final reports = buildSampleReports();

      final last7 = computeAdminAnalytics(
        reports,
        const AdminAnalyticsFilter(
          datePreset: AnalyticsDatePreset.last7Days,
          selectedKpi: 'Pending',
        ),
        now: fixedNow,
      );

      // Even when Pending KPI is selected, trend reflects full Last 7 Days timeline
      final totalIncoming =
          last7.trendBuckets.fold<int>(0, (acc, b) => acc + b.incoming);
      final totalResolved =
          last7.trendBuckets.fold<int>(0, (acc, b) => acc + b.resolved);
      final totalUnresolved =
          last7.trendBuckets.fold<int>(0, (acc, b) => acc + b.unresolved);
      expect(last7.trendGranularity, AnalyticsTrendGranularity.daily);
      expect(totalIncoming, 4);
      expect(totalResolved, 1);
      expect(totalUnresolved, 1);

      // Export list respects the single selected KPI (Pending -> 1 case)
      expect(last7.exportReports.length, 1);
      expect(last7.exportReports.single.reportId, 'ILL0001');
    });

    test('builds RFC-4180 escaped CSV for exported reports', () {
      final csv = buildFilteredReportsCsv(buildSampleReports().take(2).toList());
      final lines = csv.trim().split('\n');
      expect(lines.length, 3);
      expect(lines.first, contains('Case ID,Type,Status,Submitted'));
      expect(lines[1], contains('"Fast convoy, loud pipes"'));
      expect(lines[2], contains('Insp. Johan (PDRM-101)'));
    });
  });

  group('AdminAnalyticsTab widget responsiveness & interactions', () {
    testWidgets(
        'enforces single KPI selection, omits removed sections, exports CSV, and fits 320px Dark Mode',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? exportedCsv;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.dark,
          home: Scaffold(
            body: AdminAnalyticsTab(
              reports: buildSampleReports(),
              nowOverride: fixedNow,
              onExportCsv: (filename, csv) async {
                exportedCsv = csv;
                return CsvExportResult(
                  downloadedFile: false,
                  message: 'Exported $filename',
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Removed filters & sections must not appear
      expect(find.text('All Scans'), findsNothing);
      expect(find.text('AI Scanned'), findsNothing);
      expect(find.text('Unscanned'), findsNothing);
      expect(find.text('Custom'), findsNothing);
      expect(find.text('Reset Filters'), findsNothing);
      expect(find.text('AI Scanned Coverage'), findsNothing);
      expect(find.text('Assigned caseload by officer & status'), findsNothing);
      expect(find.text('Hotspots & Peak Activity'), findsNothing);
      expect(find.textContaining('Matching Cases'), findsNothing);

      // New sections & 3-series trend legend appear
      expect(find.text('Weekly Hotspot Zones'), findsOneWidget);
      expect(find.text('Gelugor / USM'), findsOneWidget);
      expect(find.text('3 sightings'), findsOneWidget);
      expect(find.text('Incoming'), findsOneWidget);

      // Select Resolved, then select Unassigned: only Unassigned stays active (mutually exclusive)
      await tester.ensureVisible(find.text('Resolved').first);
      await tester.tap(find.text('Resolved').first);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Unassigned').first);
      await tester.tap(find.text('Unassigned').first);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Export CSV'));
      await tester.tap(find.text('Export CSV'));
      await tester.pumpAndSettle();

      // Unassigned has 2 cases (r1, r5) -> header + 2 rows = 3 lines (NOT intersection with Resolved)
      expect(exportedCsv, isNotNull);
      expect(exportedCsv!.trim().split('\n').length, 3);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'renders balanced side-by-side layout on wide 1280px Light Mode with 0 cases',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: AdminAnalyticsTab(
            reports: const [],
            nowOverride: fixedNow,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('0.0%'), findsOneWidget);
      expect(find.text('N/A'), findsOneWidget);
      expect(find.text('No assigned officer caseload yet.'), findsOneWidget);
      expect(
        find.textContaining('No hotspot zones this week'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
