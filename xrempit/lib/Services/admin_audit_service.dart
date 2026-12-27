import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'fetch_report_service.dart';
import 'firestore_service.dart';

class RegisteredOfficer {
  final String uid;
  final String name;
  final String badgeNumber;
  final String station;
  final String email;

  const RegisteredOfficer({
    required this.uid,
    required this.name,
    required this.badgeNumber,
    this.station = '',
    this.email = '',
  });

  String get displayName => name.trim().isNotEmpty ? name.trim() : email.trim();

  String get displayLabel => formatAssignedOfficerLabel(
        name: displayName,
        badge: badgeNumber,
      );

  bool matchesQuery(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return displayName.toLowerCase().contains(q) ||
        badgeNumber.toLowerCase().contains(q);
  }

  factory RegisteredOfficer.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? const {};
    final name = (data['name'] ?? data['username'] ?? '').toString().trim();
    final badge =
        (data['badgeNumber'] ?? data['badge'] ?? '').toString().trim();
    return RegisteredOfficer(
      uid: doc.id,
      name: name,
      badgeNumber: badge,
      station: data['station']?.toString().trim() ?? '',
      email: data['email']?.toString().trim() ?? '',
    );
  }
}

Future<List<RegisteredOfficer>> fetchRegisteredOfficers() async {
  final snapshot = await firestoreDb
      .collection('users')
      .where('role', isEqualTo: 'police')
      .get();
  final officers =
      snapshot.docs.map(RegisteredOfficer.fromFirestore).toList();
  officers.sort((a, b) {
    final nameCompare =
        a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
    if (nameCompare != 0) return nameCompare;
    return a.badgeNumber.toLowerCase().compareTo(b.badgeNumber.toLowerCase());
  });
  return officers;
}

Future<String> _resolveCurrentAdminName(User user) async {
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
  return adminName;
}

Future<void> assignReportToOfficer({
  required String docId,
  required String currentStatus,
  required RegisteredOfficer officer,
  String previousOfficerLabel = '',
}) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) {
    throw StateError('Admin user must be signed in to assign an officer.');
  }

  final adminName = await _resolveCurrentAdminName(user);
  final officerName = officer.displayName;
  final officerBadge = officer.badgeNumber.trim();
  final officerLabel = officer.displayLabel;
  final prevLabel = previousOfficerLabel.trim();

  final reportRef = firestoreDb.collection('reports').doc(docId);
  final auditRef = reportRef.collection('audit_logs').doc();

  final note = prevLabel.isEmpty
      ? 'Assigned officer: $officerLabel'
      : 'Reassigned officer from $prevLabel to $officerLabel';

  final batch = firestoreDb.batch();
  batch.update(reportRef, {
    'assignedOfficerUid': officer.uid,
    'assignedOfficerName': officerName,
    'assignedOfficerBadge': officerBadge,
    'assignedOfficer': officerLabel,
    'assignedAt': FieldValue.serverTimestamp(),
    'assignedBy': adminName,
    'updatedAt': FieldValue.serverTimestamp(),
    'updatedBy': adminName,
  });
  batch.set(
    auditRef,
    buildAuditLogPayload(
      fromStatus: currentStatus,
      toStatus: currentStatus,
      changedBy: user.uid,
      changedByName: adminName,
      note: note,
    ),
  );

  await batch.commit();
}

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

  final adminName = await _resolveCurrentAdminName(user);

  final reportRef = firestoreDb.collection('reports').doc(docId);
  final auditRef = reportRef.collection('audit_logs').doc();

  final batch = firestoreDb.batch();
  batch.update(reportRef, {
    'Status': toStatus,
    'isResolved': isSolvedStatus(toStatus),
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
