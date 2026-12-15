import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../Models/police_case_status.dart';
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

int reportPriorityRank(String status, String type) {
  final normalizedStatus = status.trim().toLowerCase();
  final normalizedType = type.trim().toUpperCase();
  if (normalizedStatus == 'pending' && normalizedType == 'SOS') return 0;
  if (normalizedStatus == 'pending') return 1;
  return 2;
}

bool matchesReportFilter(String filter, String status, String type) {
  final normalizedFilter = filter.trim().toLowerCase();
  final parsedStatus = parseCaseStatus(status);
  final normalizedType = type.trim().toUpperCase();

  switch (normalizedFilter) {
    case 'all':
      return true;
    case 'sos':
      return !parsedStatus.isResolved && normalizedType == 'SOS';
    case 'pending':
      return parsedStatus == CaseStatus.pending;
    case 'in progress':
      return parsedStatus == CaseStatus.inProgress;
    case 'unresolved':
      return parsedStatus == CaseStatus.unresolved;
    case 'solved':
    case 'resolved':
      return parsedStatus.isResolved;
    default:
      return true;
  }
}