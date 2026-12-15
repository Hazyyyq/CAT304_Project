import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firestore_service.dart';

const List<String> adminAuditStatuses = [
  'Pending',
  'In Progress',
  'Resolved',
  'Unresolved',
];

String normalizeAuditStatus(String status) {
  switch (status.trim().toLowerCase()) {
    case 'in progress':
      return 'In Progress';
    case 'solved':
    case 'resolved':
      return 'Resolved';
    case 'unresolved':
      return 'Unresolved';
    case 'pending':
    default:
      return 'Pending';
  }
}

Map<String, dynamic> buildAuditLogPayload({
  required String fromStatus,
  required String toStatus,
  required String changedBy,
  required String changedByName,
  String note = '',
  String evidenceURL = '',
  Object? timestamp,
}) {
  return {
    'fromStatus': fromStatus,
    'toStatus': toStatus,
    'changedBy': changedBy,
    'changedByName': changedByName,
    'note': note.trim(),
    'evidenceURL': evidenceURL.trim(),
    'timestamp': timestamp ?? FieldValue.serverTimestamp(),
  };
}

Future<void> auditReportStatusUpdate({
  required String docId,
  required String fromStatus,
  required String toStatus,
  String note = '',
}) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) {
    throw StateError('Admin user must be signed in to audit report status.');
  }

  String adminName = user.email ?? 'Admin';
  try {
    final userDoc = await firestoreDb.collection('users').doc(user.uid).get();
    final fetchedName = userDoc.data()?['name']?.toString().trim() ?? '';
    if (fetchedName.isNotEmpty) {
      adminName = fetchedName;
    }
  } catch (_) {
    // Keep email/Admin fallback if user profile read fails.
  }

  final reportRef = firestoreDb.collection('reports').doc(docId);
  final auditRef = reportRef.collection('audit_logs').doc();

  final batch = firestoreDb.batch();
  batch.update(reportRef, {
    'Status': toStatus,
    'updatedAt': FieldValue.serverTimestamp(),
    'updatedBy': adminName,
  });
  batch.set(
    auditRef,
    buildAuditLogPayload(
      fromStatus: fromStatus,
      toStatus: toStatus,
      changedBy: user.uid,
      changedByName: adminName,
      note: note,
    ),
  );

  await batch.commit();
}
