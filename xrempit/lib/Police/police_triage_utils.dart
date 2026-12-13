import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';

import '../Models/police_case_status.dart';
import '../Services/fetch_report_service.dart';

const List<String> policeFilters = [
  'All',
  'SOS',
  'Pending',
  'In Progress',
  'Unresolved',
  'Resolved',
];

bool hasValidGeoPoint(GeoPoint? point) {
  return point != null && (point.latitude != 0 || point.longitude != 0);
}

bool matchesPoliceFilter(String filter, ReportDetails report) {
  final normalizedFilter = filter.trim().toLowerCase();
  final parsedStatus = parseCaseStatus(report.status);
  final normalizedType = report.type.trim().toUpperCase();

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
    case 'resolved':
    case 'solved':
      return parsedStatus.isResolved;
    default:
      return true;
  }
}

bool matchesPoliceSearch(String query, ReportDetails report) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return true;
  return report.reportId.toLowerCase().contains(needle) ||
      report.type.toLowerCase().contains(needle) ||
      report.location.toLowerCase().contains(needle) ||
      report.description.toLowerCase().contains(needle) ||
      report.username.toLowerCase().contains(needle);
}

List<ReportDetails> filterAndSortPoliceReports(
  List<ReportDetails> reports, {
  String filter = 'All',
  String query = '',
}) {
  final filtered = reports
      .where(
        (report) =>
            matchesPoliceFilter(filter, report) &&
            matchesPoliceSearch(query, report),
      )
      .toList();

  filtered.sort((a, b) {
    final rankCompare = policePriorityRank(a.status, a.type)
        .compareTo(policePriorityRank(b.status, b.type));
    if (rankCompare != 0) return rankCompare;
    final timeCompare = b.timestamp.compareTo(a.timestamp);
    if (timeCompare != 0) return timeCompare;
    return a.reportId.compareTo(b.reportId);
  });

  return filtered;
}

Future<bool> openGoogleMapsForPoint(
  GeoPoint point, {
  Future<bool> Function(Uri uri)? launcher,
}) async {
  if (!hasValidGeoPoint(point)) return false;
  final uri = Uri.parse(
    'https://www.google.com/maps/search/?api=1&query=${point.latitude},${point.longitude}',
  );
  try {
    final launch = launcher ??
        (Uri target) => launchUrl(target, mode: LaunchMode.externalApplication);
    return await launch(uri);
  } catch (_) {
    return false;
  }
}
