import 'package:cloud_firestore/cloud_firestore.dart';

import '../Models/police_action_report.dart';
import '../Models/police_case_status.dart';
import 'firestore_service.dart';

abstract class PoliceActionStore {
  Future<void> commitAction({
    required String reportDocId,
    required Map<String, dynamic> reportUpdates,
    required Map<String, dynamic> actionData,
  });

  Stream<List<PoliceActionReport>> watchActionsForReport(String reportDocId);
}

class FirestorePoliceActionStore implements PoliceActionStore {
  @override
  Future<void> commitAction({
    required String reportDocId,
    required Map<String, dynamic> reportUpdates,
    required Map<String, dynamic> actionData,
  }) async {
    final batch = firestoreDb.batch();
    final actionDoc = firestoreDb.collection('police_actions').doc();
    final reportDoc = firestoreDb.collection('reports').doc(reportDocId);

    batch.set(actionDoc, actionData);
    batch.update(reportDoc, reportUpdates);
    await batch.commit();
  }

  @override
  Stream<List<PoliceActionReport>> watchActionsForReport(String reportDocId) {
    return firestoreDb
        .collection('police_actions')
        .where('reportDocId', isEqualTo: reportDocId)
        .snapshots()
        .map((snapshot) {
      final actions =
          snapshot.docs.map(PoliceActionReport.fromFirestore).toList();
      // Sort client-side to avoid requiring a Firestore composite index.
      actions.sort((a, b) => b.actionTakenAt.compareTo(a.actionTakenAt));
      return actions;
    });
  }
}

class PoliceActionService {
  final PoliceActionStore _store;

  PoliceActionService({PoliceActionStore? store})
      : _store = store ?? FirestorePoliceActionStore();

  Future<void> submitAction(PoliceActionReport action) async {
    final validationError = action.validate();
    if (validationError != null) {
      throw ArgumentError(validationError);
    }

    final actionData = action.toFirestore();
    final reportUpdates = <String, dynamic>{
      'Status': action.status.firestoreValue,
      'lastActionSummary': action.actionSummary.trim(),
      'lastActionBy': action.officerName.trim(),
      'lastActionBadge': action.officerBadge.trim(),
      'lastActionAt': Timestamp.fromDate(action.actionTakenAt),
      'isResolved': action.status.isResolved,
    };

    await _store.commitAction(
      reportDocId: action.reportDocId.trim(),
      reportUpdates: reportUpdates,
      actionData: actionData,
    );
  }

  Stream<List<PoliceActionReport>> watchCaseActions(String reportDocId) {
    return _store.watchActionsForReport(reportDocId.trim());
  }
}
