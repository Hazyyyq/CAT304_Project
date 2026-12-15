import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xrempit/Models/police_action_report.dart';
import 'package:xrempit/Models/police_case_status.dart';

void main() {
  PoliceActionReport buildAction({
    String reportDocId = 'doc-123',
    String officerUid = 'uid-1',
    CaseStatus status = CaseStatus.inProgress,
    String actionSummary = 'Patrol unit dispatched to Lebuhraya Tun Dr Lim.',
    List<String> evidenceRefs = const ['ev-1'],
  }) {
    return PoliceActionReport(
      id: 'act-1',
      reportDocId: reportDocId,
      reportCode: 'ILL0001',
      officerUid: officerUid,
      officerName: 'Insp. Johan',
      officerBadge: 'PDRM-1042',
      status: status,
      actionSummary: actionSummary,
      roadblockLocation: 'Gelugor Toll',
      evidenceRefs: evidenceRefs,
      actionTakenAt: DateTime(2026, 12, 11, 22, 0),
    );
  }

  test('validate rejects Pending outcome, short summary, and Resolved without evidence', () {
    expect(buildAction(status: CaseStatus.pending).validate(), isNotNull);
    expect(buildAction(actionSummary: 'ok').validate(), isNotNull);
    expect(buildAction(reportDocId: '').validate(), isNotNull);
    expect(buildAction(officerUid: '').validate(), isNotNull);
    expect(
      buildAction(status: CaseStatus.resolved, evidenceRefs: const []).validate(),
      isNotNull,
    );
  });

  test('validate accepts valid In Progress, Unresolved, and Resolved actions', () {
    expect(buildAction(status: CaseStatus.inProgress, evidenceRefs: const []).validate(), isNull);
    expect(buildAction(status: CaseStatus.unresolved, evidenceRefs: const []).validate(), isNull);
    expect(buildAction(status: CaseStatus.resolved, evidenceRefs: const ['ev-1']).validate(), isNull);
  });

  test('toFirestore and fromMap round-trip preserves all fields', () {
    final original = buildAction(status: CaseStatus.resolved);
    final map = original.toFirestore();

    expect(map['status'], 'Resolved');
    expect(map['actionTakenAt'], isA<Timestamp>());

    final restored = PoliceActionReport.fromMap('act-1', map);
    expect(restored.reportDocId, original.reportDocId);
    expect(restored.reportCode, original.reportCode);
    expect(restored.officerBadge, original.officerBadge);
    expect(restored.status, CaseStatus.resolved);
    expect(restored.evidenceRefs, ['ev-1']);
  });
}
