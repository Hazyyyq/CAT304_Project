import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firestore_service.dart';

class ReportDetails {
  final String docId;
  final String reportId;
  final String description;
  final String location;
  final String status;
  final String type;
  final DateTime timestamp;
  final GeoPoint? geoPoint;
  final String userId;
  final String username;
  final String imageURL;
  final String lastActionSummary;
  final String lastActionBy;
  final String lastActionBadge;
  final DateTime? lastActionAt;

  ReportDetails({
    required this.docId,
    required this.reportId,
    required this.description,
    required this.location,
    required this.status,
    required this.type,
    required this.timestamp,
    this.geoPoint,
    this.userId = '',
    this.username = '',
    this.imageURL = '',
    this.lastActionSummary = '',
    this.lastActionBy = '',
    this.lastActionBadge = '',
    this.lastActionAt,
  });

  factory ReportDetails.fromMap(String docId, Map<String, dynamic> data) {
    final rawTime = data['Time'];
    final DateTime parsedTime = rawTime is Timestamp
        ? rawTime.toDate()
        : (rawTime is DateTime ? rawTime : DateTime.now());

    final rawActionAt = data['lastActionAt'];
    final DateTime? parsedActionAt = rawActionAt is Timestamp
        ? rawActionAt.toDate()
        : (rawActionAt is DateTime ? rawActionAt : null);

    final rawGeo = data['GeoPoint'];
    return ReportDetails(
      docId: docId,
      reportId: data['ID']?.toString() ?? '',
      description: data['Details']?.toString() ?? '',
      location: data['Location']?.toString() ?? '',
      status: data['Status']?.toString() ?? '',
      type: data['Type']?.toString() ?? '',
      timestamp: parsedTime,
      geoPoint: rawGeo is GeoPoint ? rawGeo : null,
      userId: data['UserID']?.toString() ?? '',
      username: data['Username']?.toString() ?? '',
      imageURL: extractReportImageUrl(data),
      lastActionSummary: data['lastActionSummary']?.toString() ?? '',
      lastActionBy: data['lastActionBy']?.toString() ?? '',
      lastActionBadge: data['lastActionBadge']?.toString() ?? '',
      lastActionAt: parsedActionAt,
    );
  }

  factory ReportDetails.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? const {};
    return ReportDetails.fromMap(doc.id, data);
  }
}

class AdminReportItem {
  final String docId;
  final String reportId;
  final String type;
  final String description;
  final String location;
  final String status;
  final DateTime timestamp;
  final bool hasServerTime;
  final GeoPoint? geoPoint;
  final String userId;
  final String username;
  final String imageURL;
  final List<String> aiViolations;
  final String assignedOfficer;
  final String officerNote;
  final String evidenceURL;
  final DateTime? updatedAt;
  final String updatedBy;

  const AdminReportItem({
    required this.docId,
    required this.reportId,
    required this.type,
    required this.description,
    required this.location,
    required this.status,
    required this.timestamp,
    required this.hasServerTime,
    this.geoPoint,
    this.userId = '',
    this.username = '',
    this.imageURL = '',
    this.aiViolations = const [],
    this.assignedOfficer = '',
    this.officerNote = '',
    this.evidenceURL = '',
    this.updatedAt,
    this.updatedBy = '',
  });

  bool get isSolved => isSolvedStatus(status);

  bool isOlderThan24h({DateTime? now}) {
    if (!hasServerTime) return false;
    return isReportOlderThan24Hours(timestamp, now: now);
  }

  factory AdminReportItem.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return AdminReportItem.fromMap(doc.id, data);
  }

  factory AdminReportItem.fromMap(String docId, Map<String, dynamic> data) {
    final rawTime = data['Time'];
    DateTime? parsedTime;
    if (rawTime is Timestamp) {
      parsedTime = rawTime.toDate();
    } else if (rawTime is DateTime) {
      parsedTime = rawTime;
    }

    final rawUpdated = data['updatedAt'] ?? data['lastActionAt'];
    DateTime? parsedUpdated;
    if (rawUpdated is Timestamp) {
      parsedUpdated = rawUpdated.toDate();
    } else if (rawUpdated is DateTime) {
      parsedUpdated = rawUpdated;
    }

    final rawViolations = data['aiViolations'];
    final List<String> violations = rawViolations is Iterable
        ? rawViolations
            .map((e) => e?.toString().trim() ?? '')
            .where((e) => e.isNotEmpty)
            .toList()
        : const [];

    final imageURL = extractReportImageUrl(data);
    final rawEvidence = data['evidenceURL'] ?? data['EvidenceURL'];

    final explicitOfficer = data['assignedOfficer']?.toString().trim() ?? '';
    final lastBy = data['lastActionBy']?.toString().trim() ?? '';
    final lastBadge = data['lastActionBadge']?.toString().trim() ?? '';
    final resolvedOfficer = explicitOfficer.isNotEmpty
        ? explicitOfficer
        : (lastBy.isNotEmpty && lastBadge.isNotEmpty
            ? '$lastBy ($lastBadge)'
            : lastBy);

    final explicitNote = data['officerNote']?.toString().trim() ?? '';
    final lastSummary = data['lastActionSummary']?.toString().trim() ?? '';
    final resolvedNote = explicitNote.isNotEmpty ? explicitNote : lastSummary;

    final explicitUpdatedBy = data['updatedBy']?.toString().trim() ?? '';
    final resolvedUpdatedBy =
        explicitUpdatedBy.isNotEmpty ? explicitUpdatedBy : lastBy;

    return AdminReportItem(
      docId: docId,
      reportId: data['ID']?.toString().trim().isNotEmpty == true
          ? data['ID'].toString().trim()
          : docId,
      type: data['Type']?.toString() ?? 'Report',
      description: data['Details']?.toString() ?? '',
      location: data['Location']?.toString() ?? '',
      status: data['Status']?.toString().trim().isNotEmpty == true
          ? data['Status'].toString().trim()
          : 'Pending',
      timestamp: parsedTime ?? DateTime.now(),
      hasServerTime: parsedTime != null,
      geoPoint: data['GeoPoint'] is GeoPoint ? data['GeoPoint'] as GeoPoint : null,
      userId: data['UserID']?.toString() ?? '',
      username: data['Username']?.toString() ?? 'Unknown',
      imageURL: imageURL,
      aiViolations: violations,
      assignedOfficer: resolvedOfficer,
      officerNote: resolvedNote,
      evidenceURL: rawEvidence?.toString().trim() ?? '',
      updatedAt: parsedUpdated,
      updatedBy: resolvedUpdatedBy,
    );
  }
}

Future<List<ReportDetails>> fetchReports() async {
  List<ReportDetails> reports = [];

  try {
    final snapshot = await firestoreDb
        .collection('reports')
        .orderBy('Time', descending: true)
        .get();

    debugPrint("Fetched ${snapshot.docs.length} reports");

    for (var doc in snapshot.docs) {
      debugPrint("Raw Firestore data: ${doc.data()}");
      reports.add(ReportDetails.fromFirestore(doc));
    }
  } catch (e) {
    debugPrint("Error fetching reports: $e");
  }

  return reports;
}

bool isSolvedStatus(String status) {
  final normalized = status.trim().toLowerCase();
  return normalized == 'solved' || normalized == 'resolved';
}

bool isPublicMapVisibleStatus(String status) {
  final normalized = status.trim().toLowerCase();
  return normalized == 'pending' || normalized == 'in progress';
}

String extractReportImageUrl(Map<String, dynamic> data) {
  final lower = data['imageURL']?.toString().trim() ?? '';
  if (lower.isNotEmpty) return lower;
  return data['ImageURL']?.toString().trim() ?? '';
}

bool isReportOlderThan24Hours(DateTime reportTime, {DateTime? now}) {
  final current = now ?? DateTime.now();
  return current.difference(reportTime) >= const Duration(hours: 24);
}

int reportPriorityRank(String status, [String type = '']) {
  final normalizedStatus = status.trim().toLowerCase();
  if (normalizedStatus == 'pending') return 0;
  if (normalizedStatus == 'in progress') return 1;
  if (normalizedStatus == 'unresolved') return 2;
  if (normalizedStatus == 'solved' || normalizedStatus == 'resolved') return 3;
  return 2;
}

bool matchesReportFilter(
  String filter,
  String status, [
  String type = '',
]) {
  return matchesAdminFilter(filter, status, isOlderThan24h: false);
}

bool matchesAdminFilter(
  String filter,
  String status, {
  bool isOlderThan24h = false,
}) {
  final normalizedFilter = filter.trim().toLowerCase();
  final normalizedStatus = status.trim().toLowerCase();
  final solved = isSolvedStatus(status);

  switch (normalizedFilter) {
    case 'all':
      return true;
    case 'all active':
    case 'all active (incl. >24h)':
      return !solved;
    case 'all active (<24h)':
    case 'active (<24h)':
      return !solved && !isOlderThan24h;
    case 'pending':
      return normalizedStatus == 'pending';
    case 'in progress':
      return normalizedStatus == 'in progress';
    case 'unresolved':
      return normalizedStatus == 'unresolved';
    case 'resolved':
    case 'solved':
      return solved;
    case '>24h':
    case '>24h only':
      return isOlderThan24h;
    default:
      return true;
  }
}

bool matchesArchiveSearch(AdminReportItem item, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return item.reportId.toLowerCase().contains(q) ||
      item.username.toLowerCase().contains(q) ||
      item.location.toLowerCase().contains(q) ||
      item.description.toLowerCase().contains(q) ||
      item.type.toLowerCase().contains(q);
}

bool matchesCategoryFilter(String category, String type) {
  final c = category.trim().toLowerCase();
  if (c == 'all' || c.isEmpty) return true;
  return type.trim().toLowerCase() == c;
}
