import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xrempit/Admins/admin_home.dart';
import 'package:xrempit/Components/report_block.dart';
import 'package:xrempit/Components/status_pill.dart';
import 'package:xrempit/Models/police_action_report.dart';
import 'package:xrempit/Models/police_case_status.dart';
import 'package:xrempit/Pages/heatmap_screen.dart';
import 'package:xrempit/Police/police_case_detail_screen.dart';
import 'package:xrempit/Services/fetch_report_service.dart';
import 'package:xrempit/Services/police_action_service.dart';
import 'package:xrempit/Theme/app_theme.dart';

class _EmptyActionStore implements PoliceActionStore {
  @override
  Future<void> commitAction({
    required String reportDocId,
    required Map<String, dynamic> reportUpdates,
    required Map<String, dynamic> actionData,
  }) async {}

  @override
  Stream<List<PoliceActionReport>> watchActionsForReport(String reportDocId) =>
      Stream.value(const []);
}

class _FixedActionStore implements PoliceActionStore {
  final List<PoliceActionReport> actions;
  _FixedActionStore(this.actions);

  @override
  Future<void> commitAction({
    required String reportDocId,
    required Map<String, dynamic> reportUpdates,
    required Map<String, dynamic> actionData,
  }) async {}

  @override
  Stream<List<PoliceActionReport>> watchActionsForReport(String reportDocId) =>
      Stream.value(actions);
}

void main() {
  group('Shared matchesReportFilter', () {
    test('handles In Progress, Unresolved, Resolved, legacy Solved, and active SOS',
        () {
      expect(
        matchesReportFilter('In Progress', 'In Progress', 'Illegal Racing'),
        isTrue,
      );
      expect(
        matchesReportFilter('Unresolved', 'Unresolved', 'Illegal Racing'),
        isTrue,
      );
      expect(
        matchesReportFilter('Resolved', 'Solved', 'Illegal Racing'),
        isTrue,
      );
      expect(
        matchesReportFilter('Resolved', 'Resolved', 'Illegal Racing'),
        isTrue,
      );
      expect(
        matchesReportFilter('Resolved', 'Pending', 'Illegal Racing'),
        isFalse,
      );
      expect(matchesReportFilter('SOS', 'Resolved', 'SOS'), isFalse);
      expect(matchesReportFilter('SOS', 'In Progress', 'SOS'), isTrue);
      expect(matchesReportFilter('SOS', 'Unresolved', 'SOS'), isTrue);
    });
  });

  testWidgets('StatusPill renders RESOLVED, SOLVED, UNRESOLVED, and IN PROGRESS',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              StatusPill(status: 'Resolved'),
              StatusPill(status: 'Solved'),
              StatusPill(status: 'Unresolved'),
              StatusPill(status: 'In Progress'),
            ],
          ),
        ),
      ),
    );

    expect(find.text('RESOLVED'), findsOneWidget);
    expect(find.text('SOLVED'), findsOneWidget);
    expect(find.text('UNRESOLVED'), findsOneWidget);
    expect(find.text('IN PROGRESS'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });

  group('Public map 24h expiry (shouldDisplayPublicMapPin)', () {
    final now = DateTime(2026, 12, 15, 20, 0);
    final recentTs = Timestamp.fromDate(now.subtract(const Duration(hours: 2)));
    final expiredTs =
        Timestamp.fromDate(now.subtract(const Duration(hours: 24, minutes: 1)));
    const validGeo = GeoPoint(5.3542, 100.3008);

    test('shows Pending, In Progress, Unresolved under 24h with valid GPS', () {
      for (final status in ['Pending', 'In Progress', 'Unresolved']) {
        expect(
          shouldDisplayPublicMapPin(
            {'Status': status, 'Time': recentTs, 'GeoPoint': validGeo},
            now: now,
          ),
          isTrue,
        );
      }
    });

    test('hides Resolved, legacy Solved, >=24h expired pins, and (0, 0) fallback',
        () {
      expect(
        shouldDisplayPublicMapPin(
          {'Status': 'Resolved', 'Time': recentTs, 'GeoPoint': validGeo},
          now: now,
        ),
        isFalse,
      );
      expect(
        shouldDisplayPublicMapPin(
          {'Status': 'Solved', 'Time': recentTs, 'GeoPoint': validGeo},
          now: now,
        ),
        isFalse,
      );
      expect(
        shouldDisplayPublicMapPin(
          {'Status': 'Unresolved', 'Time': expiredTs, 'GeoPoint': validGeo},
          now: now,
        ),
        isFalse,
      );
      expect(
        shouldDisplayPublicMapPin(
          {
            'Status': 'Pending',
            'Time': recentTs,
            'GeoPoint': const GeoPoint(0, 0),
          },
          now: now,
        ),
        isFalse,
      );
    });
  });

  testWidgets('ReportBlock displays public Police Update only when present',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              ReportBlock(
                reportId: 'ILL0001',
                title: 'Illegal Racing',
                description: 'Convoy near highway',
                date: '2026-12-15',
                status: 'In Progress',
                location: 'Gelugor',
                time: '20:00:00',
                type: 'Illegal Racing',
                lastActionSummary: 'Patrol unit deployed to Gelugor exit.',
              ),
              ReportBlock(
                reportId: 'ILL0002',
                title: 'Gathering',
                description: 'Loud exhausts',
                date: '2026-12-15',
                status: 'Pending',
                location: 'USM',
                time: '20:10:00',
                type: 'Gathering',
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Police Update'), findsOneWidget);
    expect(find.text('Patrol unit deployed to Gelugor exit.'), findsOneWidget);
  });

  testWidgets(
      'AdminHomePage supports police filters, updates to Resolved/Unresolved, and opens read-only Police Actions',
      (tester) async {
    expect(
      AdminHomePage.adminFilters,
      ['All', 'SOS', 'Pending', 'In Progress', 'Unresolved', 'Resolved'],
    );

    final statusUpdates = <(String, String)>[];
    final reports = [
      ReportDetails(
        docId: 'doc-1',
        reportId: 'ILL0001',
        description: 'Speeding convoy',
        location: 'Gelugor',
        status: 'In Progress',
        type: 'Illegal Racing',
        timestamp: DateTime(2026, 12, 15, 19, 0),
        username: 'Ali',
        lastActionSummary: 'Roadblock active at exit 4.',
      ),
      ReportDetails(
        docId: 'doc-2',
        reportId: 'ILL0002',
        description: 'Past case',
        location: 'USM',
        status: 'Solved',
        type: 'Gathering',
        timestamp: DateTime(2026, 12, 15, 18, 0),
        username: 'Aiman',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: AdminHomePage(
          reportsStream: Stream.value(reports),
          actionService: PoliceActionService(store: _EmptyActionStore()),
          onUpdateStatus: (docId, newStatus) async {
            statusUpdates.add((docId, newStatus));
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('In Progress (1)'), findsOneWidget);
    expect(find.text('Resolved (1)'), findsOneWidget);
    expect(find.textContaining('Roadblock active at exit 4.'), findsOneWidget);

    await tester.tap(find.text('Mark as Resolved'));
    await tester.pumpAndSettle();
    expect(statusUpdates, [('doc-1', 'Resolved')]);

    ScaffoldMessenger.of(
      tester.element(find.byType(AdminHomePage)),
    ).clearSnackBars();
    await tester.ensureVisible(find.text('Mark as Unresolved'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark as Unresolved'));
    await tester.pumpAndSettle();
    expect(statusUpdates, [('doc-1', 'Resolved'), ('doc-2', 'Unresolved')]);

    await tester.ensureVisible(find.text('Police Actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Police Actions').first);
    await tester.pumpAndSettle();
    expect(find.byType(PoliceCaseDetailScreen), findsOneWidget);
    expect(find.text('Record Police Action'), findsNothing);
  });

  testWidgets(
      'PoliceCaseDetailScreen preserves Admin status when existing police action is not newer',
      (tester) async {
    final olderActionTime = DateTime(2026, 12, 15, 18, 30);
    final actionStore = _FixedActionStore([
      PoliceActionReport(
        id: 'act-old',
        reportDocId: 'doc-1',
        reportCode: 'ILL0001',
        officerUid: 'uid-1',
        officerName: 'Insp. Johan',
        officerBadge: 'PDRM-1042',
        status: CaseStatus.inProgress,
        actionSummary: 'Initial patrol dispatch.',
        actionTakenAt: olderActionTime,
      ),
    ]);

    final adminResolvedReport = ReportDetails(
      docId: 'doc-1',
      reportId: 'ILL0001',
      description: 'Speeding convoy',
      location: 'Gelugor',
      status: 'Resolved',
      type: 'Illegal Racing',
      timestamp: DateTime(2026, 12, 15, 18, 0),
      username: 'Ali',
      lastActionSummary: 'Initial patrol dispatch.',
      lastActionAt: olderActionTime,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PoliceCaseDetailScreen(
          report: adminResolvedReport,
          actionService: PoliceActionService(store: actionStore),
          allowRecordAction: false,
          now: DateTime(2026, 12, 15, 19, 0),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cleared from public map (Resolved)'), findsOneWidget);
    expect(find.text('RESOLVED'), findsOneWidget);
    expect(find.text('Initial patrol dispatch.'), findsOneWidget);
  });
}
