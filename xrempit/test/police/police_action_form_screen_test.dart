import 'dart:async';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xrempit/Models/police_action_report.dart';
import 'package:xrempit/Models/police_case_status.dart';
import 'package:xrempit/Pages/camera_screen.dart';
import 'package:xrempit/Police/police_action_form_screen.dart';
import 'package:xrempit/Services/evidence_upload_service.dart';
import 'package:xrempit/Services/fetch_report_service.dart';
import 'package:xrempit/Services/police_action_service.dart';
import 'package:xrempit/Theme/app_theme.dart';

class RecordingActionStore implements PoliceActionStore {
  final List<PoliceActionReport> committed = [];
  Completer<void>? gate;
  Object? errorToThrow;

  @override
  Future<void> commitAction({
    required String reportDocId,
    required Map<String, dynamic> reportUpdates,
    required Map<String, dynamic> actionData,
  }) async {
    if (gate != null) await gate!.future;
    if (errorToThrow != null) throw errorToThrow!;
    committed.add(PoliceActionReport.fromMap('act-1', actionData));
  }

  @override
  Stream<List<PoliceActionReport>> watchActionsForReport(String reportDocId) =>
      const Stream.empty();
}

class RecordingEvidenceStore implements EvidenceStorageStore {
  int saveCalls = 0;

  @override
  Future<String> saveEvidence({
    required String reportDocId,
    required EvidenceItem item,
  }) async {
    saveCalls++;
    return 'evidence:ev-$saveCalls';
  }

  @override
  Future<Uint8List?> loadEvidenceBytes(String evidenceRef) async => null;
}

void main() {
  final sampleReport = ReportDetails(
    docId: 'doc-1',
    reportId: 'ILL0001',
    description: 'Group racing near USM',
    location: 'Gelugor',
    status: 'Pending',
    type: 'Illegal Racing',
    timestamp: DateTime(2026, 12, 15, 18, 0),
  );

  testWidgets('blocks Resolved without evidence or short summary before upload',
      (tester) async {
    final actionStore = RecordingActionStore();
    final evidenceStore = RecordingEvidenceStore();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PoliceActionFormScreen(
          report: sampleReport,
          actionService: PoliceActionService(store: actionStore),
          evidenceService: EvidenceUploadService(store: evidenceStore),
          officerLoader: () async => (
            uid: 'uid-1',
            name: 'Insp. Johan',
            badge: 'PDRM-1042',
          ),
        ),
      ),
    );

    await tester.tap(find.text('Resolved'));
    await tester.enterText(
      find.byKey(const Key('action_summary_field')),
      'ok',
    );
    await tester.tap(find.text('Submit Official Action'));
    await tester.pump();
    expect(find.textContaining('at least 5 characters'), findsOneWidget);
    expect(evidenceStore.saveCalls, 0);

    await tester.enterText(
      find.byKey(const Key('action_summary_field')),
      'Cleared roadblock completely.',
    );
    await tester.tap(find.text('Submit Official Action'));
    await tester.pump();

    expect(find.textContaining('Visual evidence is required'), findsOneWidget);
    expect(evidenceStore.saveCalls, 0);
    expect(actionStore.committed, isEmpty);
  });

  testWidgets(
      'uploads evidence, submits action atomically, and locks UI while in flight',
      (tester) async {
    final actionStore = RecordingActionStore()..gate = Completer<void>();
    final evidenceStore = RecordingEvidenceStore();
    final fakeBytes = Uint8List.fromList([137, 80, 78, 71]);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PoliceActionFormScreen(
          report: sampleReport,
          actionService: PoliceActionService(store: actionStore),
          evidenceService: EvidenceUploadService(store: evidenceStore),
          onPickGallery: () async =>
              EvidenceItem(name: 'roadblock.jpg', bytes: fakeBytes),
          officerLoader: () async => (
            uid: 'uid-1',
            name: 'Insp. Johan',
            badge: 'PDRM-1042',
          ),
        ),
      ),
    );

    await tester.tap(find.text('Resolved'));
    await tester.tap(find.text('Choose from Gallery'));
    await tester.pump();
    expect(find.text('roadblock.jpg'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('roadblock_location_field')),
      'Jalan Sultan Azlan Shah',
    );
    await tester.enterText(
      find.byKey(const Key('action_summary_field')),
      'Dispersed 8 motorcycles and mounted roadblock.',
    );

    await tester.tap(find.text('Submit Official Action'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Unresolved')).onSelected,
      isNull,
    );
    expect(
      tester.widget<TextField>(find.byKey(const Key('action_summary_field'))).enabled,
      isFalse,
    );
    expect(
      tester.widget<Chip>(find.byType(Chip)).onDeleted,
      isNull,
    );

    actionStore.gate!.complete();
    await tester.pumpAndSettle();

    expect(evidenceStore.saveCalls, 1);
    expect(actionStore.committed.length, 1);
    expect(actionStore.committed.single.status, CaseStatus.resolved);
    expect(actionStore.committed.single.evidenceRefs, ['evidence:ev-1']);
    expect(actionStore.committed.single.officerBadge, 'PDRM-1042');
  });

  testWidgets(
      'preserves text and attachments on failure and handles picker errors cleanly',
      (tester) async {
    final actionStore = RecordingActionStore()
      ..errorToThrow = Exception('network offline');
    final evidenceStore = RecordingEvidenceStore();
    var pickAttempts = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PoliceActionFormScreen(
          report: sampleReport,
          actionService: PoliceActionService(store: actionStore),
          evidenceService: EvidenceUploadService(store: evidenceStore),
          onPickGallery: () async {
            pickAttempts++;
            if (pickAttempts == 1) throw Exception('permission denied');
            return EvidenceItem(
              name: 'proof.jpg',
              bytes: Uint8List.fromList([1, 2, 3]),
            );
          },
          officerLoader: () async => (
            uid: 'uid-1',
            name: 'Insp. Johan',
            badge: 'PDRM-1042',
          ),
        ),
      ),
    );

    // First pick fails cleanly with SnackBar instead of unhandled exception
    await tester.tap(find.text('Choose from Gallery'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not attach photo'), findsOneWidget);
    ScaffoldMessenger.of(
      tester.element(find.byType(PoliceActionFormScreen)),
    ).clearSnackBars();
    await tester.pumpAndSettle();

    // Second pick succeeds
    await tester.tap(find.text('Choose from Gallery'));
    await tester.pumpAndSettle();
    expect(find.text('proof.jpg'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('roadblock_location_field')),
      'Bayan Lepas',
    );
    await tester.enterText(
      find.byKey(const Key('action_summary_field')),
      'Patrol unit investigating location.',
    );
    await tester.ensureVisible(find.text('Submit Official Action'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit Official Action'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Failed to submit action'), findsOneWidget);
    expect(find.text('Bayan Lepas'), findsOneWidget);
    expect(find.text('Patrol unit investigating location.'), findsOneWidget);
    expect(find.text('proof.jpg'), findsOneWidget);
  });

  testWidgets('Take Photo opens CameraService instead of file picker',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: PoliceActionFormScreen(
          report: sampleReport,
          actionService: PoliceActionService(store: RecordingActionStore()),
          evidenceService: EvidenceUploadService(store: RecordingEvidenceStore()),
        ),
      ),
    );

    await tester.tap(find.text('Take Photo'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final cameraFinder = find.byType(CameraService);
    expect(cameraFinder, findsOneWidget);
    expect(
      tester.widget<CameraService>(cameraFinder).resolution,
      ResolutionPreset.medium,
    );
  });
}
