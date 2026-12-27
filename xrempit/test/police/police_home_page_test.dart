import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xrempit/Components/report_image_preview.dart';
import 'package:xrempit/Models/police_action_report.dart';
import 'package:xrempit/Police/police_case_detail_screen.dart';
import 'package:xrempit/Police/police_home_page.dart';
import 'package:xrempit/Services/fetch_report_service.dart';
import 'package:xrempit/Services/police_action_service.dart';
import 'package:xrempit/Theme/app_theme.dart';

class EmptyActionStore implements PoliceActionStore {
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

void main() {
  final sampleReports = [
    ReportDetails(
      docId: 'doc-1',
      reportId: 'ILL0001',
      description: '',
      location: '',
      status: 'Solved',
      type: 'Illegal Racing',
      timestamp: DateTime(2026, 12, 13, 19, 0),
      geoPoint: const GeoPoint(0, 0),
      username: '',
    ),
    ReportDetails(
      docId: 'doc-2',
      reportId: 'GAT0001',
      description: 'Blocking intersection',
      location: 'USM Main Gate',
      status: 'Pending',
      type: 'Gathering',
      timestamp: DateTime(2026, 12, 13, 18, 0),
      geoPoint: const GeoPoint(5.3542, 100.3008),
      username: 'Haziq',
      lastActionSummary: 'Unit en route',
    ),
  ];

  testWidgets(
      'sorts by priority, filters, searches, clears search, navigates to details, and fits 320px width',
      (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = StreamController<List<ReportDetails>>.broadcast();
    addTearDown(controller.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PoliceHomePage(
          reportsStream: controller.stream,
          actionService: PoliceActionService(store: EmptyActionStore()),
          now: DateTime(2026, 12, 13, 20, 0),
        ),
      ),
    );

    controller.add(sampleReports);
    await tester.pumpAndSettle();

    expect(find.text('SOS'), findsNothing);
    expect(find.text('GAT0001'), findsOneWidget);
    expect(find.text('ILL0001'), findsOneWidget);
    expect(find.text('Unit en route'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('GAT0001')).dy,
      lessThan(tester.getTopLeft(find.text('ILL0001')).dy),
    );

    // Filter to Resolved (must include legacy Solved)
    await tester.scrollUntilVisible(
      find.text('Resolved (1)'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Resolved (1)'));
    await tester.pumpAndSettle();
    expect(find.text('ILL0001'), findsOneWidget);
    expect(find.text('GAT0001'), findsNothing);

    // Back to All and search
    await tester.scrollUntilVisible(
      find.text('All (2)'),
      -100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('All (2)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'USM');
    await tester.pumpAndSettle();
    expect(find.text('GAT0001'), findsOneWidget);
    expect(find.text('ILL0001'), findsNothing);

    // Clear search restores both
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('ILL0001'), findsOneWidget);

    // Open Case Details
    await tester.tap(find.text('Case Details').first);
    await tester.pumpAndSettle();
    expect(find.byType(PoliceCaseDetailScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders readable error state when reports stream errors',
      (tester) async {
    final controller = StreamController<List<ReportDetails>>.broadcast();
    addTearDown(controller.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PoliceHomePage(
          reportsStream: controller.stream,
          actionService: PoliceActionService(store: EmptyActionStore()),
        ),
      ),
    );

    controller.addError(Exception('offline'));
    await tester.pump();
    expect(find.textContaining('Failed to load reports'), findsOneWidget);
  });

  testWidgets('Live Map opens with back navigation and 320px card handles long docId + In Progress',
      (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = StreamController<List<ReportDetails>>.broadcast();
    addTearDown(controller.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PoliceHomePage(
          reportsStream: controller.stream,
          actionService: PoliceActionService(store: EmptyActionStore()),
          liveMapScreen: const Center(child: Text('MAP_STUB')),
          profileScreen: const Scaffold(
            body: Center(child: Text('PROFILE_STUB')),
          ),
        ),
      ),
    );

    controller.add([
      ReportDetails(
        docId: 'abcdefghijklmnopqrst',
        reportId: '',
        description: 'Convoy spotted',
        location: 'Gelugor',
        status: 'In Progress',
        type: 'Illegal Racing',
        timestamp: DateTime(2026, 12, 13, 19, 0),
      ),
    ]);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.map_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Live Map'), findsOneWidget);
    expect(find.text('MAP_STUB'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('POLICE'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.account_circle_outlined));
    await tester.pumpAndSettle();
    expect(find.text('PROFILE_STUB'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'renders reported image on the right side of the Police report card without 320px overflow',
      (tester) async {
    const samplePngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a8XQAAAAASUVORK5CYII=';

    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final reportWithPhoto = ReportDetails.fromMap('doc-photo', {
      'ID': 'ILL0031',
      'Type': 'Illegal Racing',
      'Details': '',
      'Location': '',
      'Status': 'Pending',
      'Username': 'testUsername',
      'Time': DateTime(2026, 12, 16, 1, 4),
      'imageURL': samplePngDataUri,
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PoliceHomePage(
          reportsStream: Stream.value([reportWithPhoto]),
          actionService: PoliceActionService(store: EmptyActionStore()),
          now: DateTime(2026, 12, 16, 2, 0),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ReportImagePreview), findsOneWidget);
    final previewCenter = tester.getCenter(find.byType(ReportImagePreview));
    final idCenter = tester.getCenter(find.text('ILL0031'));
    expect(previewCenter.dx, greaterThan(idCenter.dx));

    final detailsCenter = tester.getCenter(find.text('Case Details'));
    final commentsCenter = tester.getCenter(find.text('Comments'));
    expect(commentsCenter.dy, closeTo(detailsCenter.dy, 2.0));
    expect(commentsCenter.dx, greaterThan(detailsCenter.dx));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Prioritize toggle appears only on Pending/In Progress, switches single active priority, and clears cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final reports = [
      ReportDetails(
        docId: 'doc-pending',
        reportId: 'ILL0101',
        description: 'Pending case',
        location: 'Gelugor',
        status: 'Pending',
        type: 'Illegal Racing',
        timestamp: DateTime(2026, 12, 16, 1, 0),
      ),
      ReportDetails(
        docId: 'doc-progress',
        reportId: 'ILL0102',
        description: 'In progress case',
        location: 'USM',
        status: 'In Progress',
        type: 'Gathering',
        timestamp: DateTime(2026, 12, 16, 2, 0),
      ),
      ReportDetails(
        docId: 'doc-resolved',
        reportId: 'ILL0103',
        description: 'Done case',
        location: 'Bayan Lepas',
        status: 'Resolved',
        type: 'Other',
        timestamp: DateTime(2026, 12, 16, 3, 0),
      ),
      ReportDetails(
        docId: 'doc-unresolved',
        reportId: 'ILL0104',
        description: 'Unresolved case',
        location: 'Jelutong',
        status: 'Unresolved',
        type: 'Other',
        timestamp: DateTime(2026, 12, 16, 4, 0),
      ),
    ];

    final priorityController = StreamController<String?>.broadcast();
    addTearDown(priorityController.close);
    String? activePriority;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PoliceHomePage(
          reportsStream: Stream.value(reports),
          prioritizedReportStream: priorityController.stream,
          onSetPrioritizedReport: (nextId) async {
            activePriority = nextId;
            priorityController.add(nextId);
          },
          actionService: PoliceActionService(store: EmptyActionStore()),
          now: DateTime(2026, 12, 16, 5, 0),
        ),
      ),
    );
    priorityController.add(null);
    await tester.pumpAndSettle();

    // Only Pending and In Progress get the Prioritize button
    expect(find.text('Prioritize'), findsNWidgets(2));
    expect(find.text('PRIORITIZED'), findsNothing);

    // Tap Prioritize on the second active card (In Progress -> doc-progress)
    await tester.ensureVisible(find.text('Prioritize').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prioritize').last);
    await tester.pumpAndSettle();

    expect(activePriority, 'doc-progress');
    expect(find.text('PRIORITIZED'), findsOneWidget);
    expect(find.text('Prioritized'), findsOneWidget);
    expect(find.text('Prioritize'), findsOneWidget);
    expect(
      find.textContaining('Prioritized: ILL0102'),
      findsOneWidget,
    );

    // Clear priority via top banner
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();

    expect(activePriority, isNull);
    expect(find.text('PRIORITIZED'), findsNothing);
    expect(find.text('Prioritize'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
