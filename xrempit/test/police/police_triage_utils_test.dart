import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xrempit/Police/police_triage_utils.dart';
import 'package:xrempit/Services/fetch_report_service.dart';

void main() {
  ReportDetails makeReport({
    required String id,
    required String status,
    String type = 'Illegal Racing',
    String location = 'Gelugor',
    String details = 'Convoy speeding',
    String username = 'Ali',
    DateTime? time,
    GeoPoint? geoPoint,
  }) {
    return ReportDetails(
      docId: 'doc-$id',
      reportId: id,
      description: details,
      location: location,
      status: status,
      type: type,
      timestamp: time ?? DateTime(2026, 12, 13, 20, 0),
      geoPoint: geoPoint,
      username: username,
    );
  }

  test('ReportDetails.fromMap parses optional police action summary fields', () {
    final ts = Timestamp.fromDate(DateTime(2026, 12, 13, 21, 0));
    final report = ReportDetails.fromMap('doc-1', {
      'ID': 'ILL0001',
      'Type': 'Illegal Racing',
      'Details': 'Near USM gate',
      'Location': 'Sungai Dua',
      'Status': 'In Progress',
      'Time': ts,
      'Username': 'Aiman',
      'lastActionSummary': 'Patrol dispatched',
      'lastActionBy': 'Insp. Johan',
      'lastActionBadge': 'PDRM-1042',
      'lastActionAt': ts,
    });

    expect(report.docId, 'doc-1');
    expect(report.lastActionSummary, 'Patrol dispatched');
    expect(report.lastActionBy, 'Insp. Johan');
    expect(report.lastActionBadge, 'PDRM-1042');
    expect(report.lastActionAt, ts.toDate());
  });

  test('hasValidGeoPoint rejects null and placeholder (0, 0)', () {
    expect(hasValidGeoPoint(null), isFalse);
    expect(hasValidGeoPoint(const GeoPoint(0, 0)), isFalse);
    expect(hasValidGeoPoint(const GeoPoint(5.3542, 100.3008)), isTrue);
  });

  test('openGoogleMapsForPoint skips (0, 0), launches directly without canLaunchUrl, and catches errors', () async {
    Uri? launchedUri;
    expect(
      await openGoogleMapsForPoint(
        const GeoPoint(0, 0),
        launcher: (uri) async {
          launchedUri = uri;
          return true;
        },
      ),
      isFalse,
    );
    expect(launchedUri, isNull);

    expect(
      await openGoogleMapsForPoint(
        const GeoPoint(5.3542, 100.3008),
        launcher: (uri) async {
          launchedUri = uri;
          return true;
        },
      ),
      isTrue,
    );
    expect(
      launchedUri.toString(),
      'https://www.google.com/maps/search/?api=1&query=5.3542,100.3008',
    );

    expect(
      await openGoogleMapsForPoint(
        const GeoPoint(5.3542, 100.3008),
        launcher: (_) async => throw Exception('platform error'),
      ),
      isFalse,
    );
  });

  test(
      'filterAndSortPoliceReports orders by priority, normalizes Solved under Resolved, excludes SOS filter, and composes search',
      () {
    expect(policeFilters.contains('SOS'), isFalse);

    final older = DateTime(2026, 12, 13, 18, 0);
    final newer = DateTime(2026, 12, 13, 20, 0);
    final reports = [
      makeReport(
          id: 'ILL0001', status: 'Solved', location: 'Bayan Lepas', time: newer),
      makeReport(
          id: 'ILL0002', status: 'Unresolved', location: 'Gelugor', time: newer),
      makeReport(
          id: 'ILL0003',
          status: 'In Progress',
          location: 'Gelugor',
          time: older),
      makeReport(
          id: 'ILL0004',
          status: 'Pending',
          location: 'George Town',
          time: older),
      makeReport(
          id: 'GAT0001',
          status: 'Pending',
          type: 'Gathering',
          location: 'USM',
          time: newer),
    ];

    final allSorted = filterAndSortPoliceReports(reports);
    expect(
      allSorted.map((r) => r.reportId).toList(),
      ['GAT0001', 'ILL0004', 'ILL0003', 'ILL0002', 'ILL0001'],
    );

    final resolvedOnly = filterAndSortPoliceReports(reports, filter: 'Resolved');
    expect(resolvedOnly.map((r) => r.reportId).toList(), ['ILL0001']);

    final gelugorInProgress = filterAndSortPoliceReports(
      reports,
      filter: 'In Progress',
      query: 'gelugor',
    );
    expect(gelugorInProgress.map((r) => r.reportId).toList(), ['ILL0003']);
  });

  test(
      'canPrioritizeStatus, resolveEffectivePrioritizedDocId, and prioritized-first sorting',
      () {
    expect(canPrioritizeStatus('Pending'), isTrue);
    expect(canPrioritizeStatus('In Progress'), isTrue);
    expect(canPrioritizeStatus('Resolved'), isFalse);
    expect(canPrioritizeStatus('Solved'), isFalse);
    expect(canPrioritizeStatus('Unresolved'), isFalse);

    final reports = [
      makeReport(id: 'ILL0010', status: 'Pending'),
      makeReport(id: 'ILL0011', status: 'In Progress'),
      makeReport(id: 'ILL0012', status: 'Resolved'),
    ];

    expect(
      resolveEffectivePrioritizedDocId(reports, 'doc-ILL0011'),
      'doc-ILL0011',
    );
    // Resolved or unassigned cases cannot stay prioritized
    expect(resolveEffectivePrioritizedDocId(reports, 'doc-ILL0012'), isNull);
    expect(resolveEffectivePrioritizedDocId(reports, 'doc-OTHER'), isNull);

    final sorted = filterAndSortPoliceReports(
      reports,
      prioritizedDocId: 'doc-ILL0011',
    );
    expect(sorted.first.reportId, 'ILL0011');
  });
}
