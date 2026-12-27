import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:xrempit/Models/police_action_report.dart';
import 'package:xrempit/Models/police_case_status.dart';
import 'package:xrempit/Services/police_action_service.dart';

class FakePoliceActionStore implements PoliceActionStore {
  String? lastReportDocId;
  Map<String, dynamic>? lastReportUpdates;
  final List<PoliceActionReport> saved = [];
  final _controller = StreamController<List<PoliceActionReport>>.broadcast();

  @override
  Future<void> commitAction({
    required String reportDocId,
    required Map<String, dynamic> reportUpdates,
    required Map<String, dynamic> actionData,
  }) async {
    lastReportDocId = reportDocId;
    lastReportUpdates = reportUpdates;
    final record =
        PoliceActionReport.fromMap('act-${saved.length + 1}', actionData);
    saved.add(record);
    _controller.add(List.unmodifiable(saved));
  }

  @override
  Stream<List<PoliceActionReport>> watchActionsForReport(String reportDocId) {
    return _controller.stream;
  }

  Future<void> close() => _controller.close();
}

void main() {
  test('submitAction throws ArgumentError when validation fails without writing',
      () async {
    final fakeStore = FakePoliceActionStore();
    addTearDown(fakeStore.close);
    final service = PoliceActionService(store: fakeStore);

    final invalid = PoliceActionReport(
      id: '',
      reportDocId: 'doc-1',
      reportCode: 'ILL0001',
      officerUid: 'uid-1',
      officerName: 'Insp. Johan',
      officerBadge: 'PDRM-1042',
      status: CaseStatus.resolved,
      actionSummary: 'Roadblock cleared racers.',
      roadblockLocation: 'Bayan Lepas',
      evidenceRefs: const [],
      actionTakenAt: DateTime(2026, 12, 11, 23, 0),
    );

    await expectLater(service.submitAction(invalid), throwsArgumentError);
    expect(fakeStore.saved, isEmpty);
  });

  test(
      'submitAction writes police_actions payload and updates report summary atomically',
      () async {
    final fakeStore = FakePoliceActionStore();
    addTearDown(fakeStore.close);
    final service = PoliceActionService(store: fakeStore);

    final valid = PoliceActionReport(
      id: '',
      reportDocId: 'doc-99',
      reportCode: 'ILL0099',
      officerUid: 'uid-1',
      officerName: 'Insp. Johan',
      officerBadge: 'PDRM-1042',
      status: CaseStatus.resolved,
      actionSummary: 'Intercepted 4 motorcycles and cleared road.',
      roadblockLocation: 'Tun Dr Lim Highway',
      evidenceRefs: const ['ev-doc-1'],
      actionTakenAt: DateTime(2026, 12, 11, 23, 5),
    );

    final streamFuture = service.watchCaseActions('doc-99').first;
    await service.submitAction(valid);
    final emitted = await streamFuture;

    expect(fakeStore.lastReportDocId, 'doc-99');
    expect(fakeStore.lastReportUpdates?['Status'], 'Resolved');
    expect(fakeStore.lastReportUpdates?['isResolved'], isTrue);
    expect(fakeStore.lastReportUpdates?['lastActionBy'], 'Insp. Johan');
    expect(fakeStore.lastReportUpdates?['lastActionBadge'], 'PDRM-1042');
    expect(fakeStore.saved.length, 1);
    expect(emitted.single.reportCode, 'ILL0099');
  });

  test('shouldClearOfficerPriorityForStatus clears only on Resolved and Unresolved',
      () {
    expect(shouldClearOfficerPriorityForStatus('Resolved'), isTrue);
    expect(shouldClearOfficerPriorityForStatus('Solved'), isTrue);
    expect(shouldClearOfficerPriorityForStatus('Unresolved'), isTrue);
    expect(shouldClearOfficerPriorityForStatus('Pending'), isFalse);
    expect(shouldClearOfficerPriorityForStatus('In Progress'), isFalse);
  });
}
