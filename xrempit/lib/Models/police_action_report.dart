import 'package:cloud_firestore/cloud_firestore.dart';

import 'police_case_status.dart';

class PoliceActionReport {
  final String id;
  final String reportDocId;
  final String reportCode;
  final String officerUid;
  final String officerName;
  final String officerBadge;
  final CaseStatus status;
  final String actionSummary;
  final String roadblockLocation;
  final List<String> evidenceRefs;
  final DateTime actionTakenAt;

  const PoliceActionReport({
    required this.id,
    required this.reportDocId,
    required this.reportCode,
    required this.officerUid,
    required this.officerName,
    required this.officerBadge,
    required this.status,
    required this.actionSummary,
    this.roadblockLocation = '',
    this.evidenceRefs = const [],
    required this.actionTakenAt,
  });

  String? validate() {
    if (reportDocId.trim().isEmpty) return 'Report document ID is required.';
    if (officerUid.trim().isEmpty) return 'Officer UID is required.';
    if (status == CaseStatus.pending) {
      return 'Select In Progress, Unresolved, or Resolved for police action.';
    }
    if (actionSummary.trim().length < 5) {
      return 'Action summary must be at least 5 characters.';
    }
    final validEvidence =
        evidenceRefs.where((ref) => ref.trim().isNotEmpty).toList();
    if (status == CaseStatus.resolved && validEvidence.isEmpty) {
      return 'Visual evidence is required to mark a case as Resolved.';
    }
    return null;
  }

  Map<String, dynamic> toFirestore({bool useServerTimestamp = false}) {
    return {
      'reportDocId': reportDocId.trim(),
      'reportCode': reportCode.trim(),
      'officerUid': officerUid.trim(),
      'officerName': officerName.trim(),
      'officerBadge': officerBadge.trim(),
      'status': status.firestoreValue,
      'actionSummary': actionSummary.trim(),
      'roadblockLocation': roadblockLocation.trim(),
      'evidenceRefs': evidenceRefs
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      'actionTakenAt': useServerTimestamp
          ? FieldValue.serverTimestamp()
          : Timestamp.fromDate(actionTakenAt),
    };
  }

  factory PoliceActionReport.fromMap(String id, Map<String, dynamic> data) {
    final rawTime = data['actionTakenAt'];
    final DateTime parsedTime;
    if (rawTime is Timestamp) {
      parsedTime = rawTime.toDate();
    } else if (rawTime is DateTime) {
      parsedTime = rawTime;
    } else {
      parsedTime = DateTime.now();
    }

    final rawRefs = data['evidenceRefs'] as List<dynamic>? ?? const [];
    return PoliceActionReport(
      id: id,
      reportDocId: data['reportDocId']?.toString() ?? '',
      reportCode: data['reportCode']?.toString() ?? '',
      officerUid: data['officerUid']?.toString() ?? '',
      officerName: data['officerName']?.toString() ?? '',
      officerBadge: data['officerBadge']?.toString() ?? '',
      status: parseCaseStatus(data['status']?.toString()),
      actionSummary: data['actionSummary']?.toString() ?? '',
      roadblockLocation: data['roadblockLocation']?.toString() ?? '',
      evidenceRefs: rawRefs
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      actionTakenAt: parsedTime,
    );
  }

  factory PoliceActionReport.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? const {};
    return PoliceActionReport.fromMap(doc.id, data);
  }
}
