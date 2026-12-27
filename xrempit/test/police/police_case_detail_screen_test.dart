import 'dart:async';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xrempit/Models/police_action_report.dart';
import 'package:xrempit/Models/police_case_status.dart';
import 'package:xrempit/Police/police_action_form_screen.dart';
import 'package:xrempit/Police/police_case_detail_screen.dart';
import 'package:xrempit/Services/evidence_upload_service.dart';
import 'package:xrempit/Services/fetch_report_service.dart';
import 'package:xrempit/Services/police_action_service.dart';
import 'package:xrempit/Theme/app_theme.dart';

class StubEvidenceStore implements EvidenceStorageStore {
  final Map<String, Uint8List?> data;
  final List<String> loadedRefs = [];
  final Set<String> errorRefs;
  Completer<void>? gate;

  StubEvidenceStore(this.data, {this.errorRefs = const {}, this.gate});

  @override
  Future<String> saveEvidence({
    required String reportDocId,
    required EvidenceItem item,
  }) async =>
      'evidence:stub';

  @override
  Future<Uint8List?> loadEvidenceBytes(String evidenceRef) async {
    loadedRefs.add(evidenceRef);
    if (gate != null) await gate!.future;
    if (errorRefs.contains(evidenceRef)) {
      throw Exception('read error');
    }
    return data[evidenceRef];
  }
}

class StubActionStore implements PoliceActionStore {
  final StreamController<List<PoliceActionReport>> controller =
      StreamController<List<PoliceActionReport>>.broadcast();
  int watchCalls = 0;

  @override
  Future<void> commitAction({
    required String reportDocId,
    required Map<String, dynamic> reportUpdates,
    required Map<String, dynamic> actionData,
  }) async {}

  @override
  Stream<List<PoliceActionReport>> watchActionsForReport(String reportDocId) {
    watchCalls++;
    return controller.stream;
  }

  Future<void> close() => controller.close();
}

void main() {
  ReportDetails sampleReport({
    GeoPoint? geoPoint,
    DateTime? timestamp,
    String status = 'Pending',
  }) {
    return ReportDetails(
      docId: 'doc-1',
      reportId: 'ILL0001',
      description: 'Group racing near highway exit',
      location: 'Gelugor Highway',
      status: status,
      type: 'Illegal Racing',
      timestamp: timestamp ?? DateTime(2026, 12, 13, 18, 0),
      geoPoint: geoPoint,
      username: 'Ali',
    );
  }

  testWidgets('renders case info, empty timeline, and hides map button for (0, 0)',
      (tester) async {
    final store = StubActionStore();
    addTearDown(store.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PoliceCaseDetailScreen(
          report: sampleReport(geoPoint: const GeoPoint(0, 0)),
          actionService: PoliceActionService(store: store),
          now: DateTime(2026, 12, 13, 20, 0),
        ),
      ),
    );

    expect(find.text('ILL0001'), findsOneWidget);
    expect(find.text('Open in Maps'), findsNothing);
    expect(find.textContaining('Visible on public map'), findsOneWidget);

    store.controller.add(const []);
    await tester.pump();
    expect(find.text('No police actions logged yet.'), findsOneWidget);
  });

  testWidgets(
      'renders timeline entries, handles stream error, and triggers map callback for valid GPS',
      (tester) async {
    final store = StubActionStore();
    addTearDown(store.close);
    GeoPoint? openedPoint;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PoliceCaseDetailScreen(
          report: sampleReport(
            geoPoint: const GeoPoint(5.3542, 100.3008),
            timestamp: DateTime(2026, 12, 11, 10, 0),
            status: 'Unresolved',
          ),
          actionService: PoliceActionService(store: store),
          onOpenMap: (pt) async => openedPoint = pt,
          now: DateTime(2026, 12, 13, 20, 0),
        ),
      ),
    );

    expect(find.textContaining('Hidden from public map'), findsOneWidget);
    await tester.tap(find.text('Open in Maps'));
    expect(openedPoint, const GeoPoint(5.3542, 100.3008));

    store.controller.add([
      PoliceActionReport(
        id: 'act-1',
        reportDocId: 'doc-1',
        reportCode: 'ILL0001',
        officerUid: 'uid-1',
        officerName: 'Insp. Johan',
        officerBadge: 'PDRM-1042',
        status: CaseStatus.inProgress,
        actionSummary: 'Roadblock mounted at Gelugor exit.',
        roadblockLocation: 'Gelugor Exit',
        evidenceRefs: const ['ev-1', 'ev-2'],
        actionTakenAt: DateTime(2026, 12, 13, 19, 30),
      ),
    ]);
    await tester.pump();

    expect(find.text('Roadblock mounted at Gelugor exit.'), findsOneWidget);
    expect(find.textContaining('PDRM-1042'), findsOneWidget);
    expect(find.text('2 evidence attachment(s)'), findsOneWidget);

    store.controller.addError(Exception('firestore offline'));
    await tester.pump();
    expect(find.textContaining('Failed to load police actions'), findsOneWidget);
  });

  testWidgets('caches action stream on rebuild and fits 320px with long docId and In Progress',
      (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = StubActionStore();
    addTearDown(store.close);

    final longIdReport = ReportDetails(
      docId: 'abcdefghijklmnopqrst',
      reportId: '',
      description: 'Test',
      location: 'Gelugor',
      status: 'In Progress',
      type: 'Illegal Racing',
      timestamp: DateTime(2026, 12, 13, 18, 0),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PoliceCaseDetailScreen(
          report: longIdReport,
          actionService: PoliceActionService(store: store),
        ),
      ),
    );

    store.controller.add([
      PoliceActionReport(
        id: 'act-1',
        reportDocId: 'abcdefghijklmnopqrst',
        reportCode: '',
        officerUid: 'uid-1',
        officerName: 'Insp. Johan',
        officerBadge: 'PDRM-1042',
        status: CaseStatus.inProgress,
        actionSummary: 'Patrol checking area.',
        actionTakenAt: DateTime(2026, 12, 13, 19, 0),
      ),
    ]);
    await tester.pump();
    expect(find.text('Patrol checking area.'), findsOneWidget);
    expect(store.watchCalls, 1);

    // Trigger rebuild via ThemeToggleButton — stream must stay cached
    await tester.tap(find.byType(ThemeToggleButton));
    await tester.pump();
    expect(store.watchCalls, 1);
    expect(find.text('Patrol checking area.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'keeps top status synced to live reportStream over stale action entries, handles evidence loading/error, and opens PoliceActionFormScreen',
      (tester) async {
    final reportController = StreamController<ReportDetails>.broadcast();
    addTearDown(reportController.close);
    final store = StubActionStore();
    addTearDown(store.close);
    final evidenceGate = Completer<void>();
    final evidenceStore = StubEvidenceStore(
      {
        'evidence:ev-1': Uint8List.fromList([137, 80, 78, 71]),
        'evidence:missing': null,
      },
      errorRefs: const {'evidence:broken'},
      gate: evidenceGate,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PoliceCaseDetailScreen(
          report: sampleReport(status: 'In Progress'),
          reportStream: reportController.stream,
          actionService: PoliceActionService(store: store),
          evidenceService: EvidenceUploadService(store: evidenceStore),
          now: DateTime(2026, 12, 13, 20, 0),
        ),
      ),
    );

    expect(find.textContaining('Visible on public map'), findsOneWidget);
    expect(find.text('IN PROGRESS'), findsOneWidget);

    // Historical police action says Resolved, but Admin set report back to In Progress
    store.controller.add([
      PoliceActionReport(
        id: 'act-1',
        reportDocId: 'doc-1',
        reportCode: 'ILL0001',
        officerUid: 'uid-1',
        officerName: 'Insp. Johan',
        officerBadge: 'PDRM-1042',
        status: CaseStatus.resolved,
        actionSummary: 'Roadblock completed.',
        evidenceRefs: const [
          'evidence:ev-1',
          'evidence:missing',
          'evidence:broken',
        ],
        actionTakenAt: DateTime(2026, 12, 15, 19, 0),
      ),
    ]);
    await tester.pump();

    // Top overview card must stay synced to reports/{docId}.Status (In Progress),
    // while timeline keeps showing the historical action's Resolved badge.
    expect(find.text('IN PROGRESS'), findsOneWidget);
    expect(find.text('RESOLVED'), findsOneWidget);
    expect(find.textContaining('Visible on public map'), findsOneWidget);

    // Live update on reportStream updates top overview immediately
    reportController.add(sampleReport(status: 'Resolved'));
    await tester.pump();
    expect(find.text('Cleared from public map (Resolved)'), findsOneWidget);
    expect(find.text('IN PROGRESS'), findsNothing);

    await tester.tap(find.text('View Evidence'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    evidenceGate.complete();
    await tester.pumpAndSettle();

    expect(
      evidenceStore.loadedRefs,
      ['evidence:ev-1', 'evidence:missing', 'evidence:broken'],
    );
    expect(find.text('Evidence Attachments'), findsOneWidget);
    expect(find.text('Evidence unavailable'), findsNWidgets(2));

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Record Police Action'));
    await tester.pumpAndSettle();
    expect(find.byType(PoliceActionFormScreen), findsOneWidget);
  });
}
