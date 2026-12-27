import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xrempit/Services/fetch_report_service.dart';

void main() {
  group('ReportDetails & AdminReportItem assignment and photo separation', () {
    test('ReportDetails reads only original imageURL and parses officer assignment', () {
      final details = ReportDetails.fromMap('doc-1', {
        'ID': 'ILL0010',
        'Type': 'Illegal Racing',
        'Details': 'Convoy near highway',
        'Location': 'Gelugor',
        'Status': 'Pending',
        'Username': 'civilian1',
        'Time': Timestamp.fromDate(DateTime(2026, 12, 20, 22, 0)),
        'imageURL': 'data:image/jpeg;base64,ORIGINAL',
        'scannedImageURL': 'data:image/jpeg;base64,SCANNED',
        'assignedOfficerUid': 'officer-uid-1',
        'assignedOfficerName': 'Insp. Farid',
        'assignedOfficerBadge': 'PDRM-4021',
      });

      expect(details.imageURL, 'data:image/jpeg;base64,ORIGINAL');
      expect(details.assignedOfficerUid, 'officer-uid-1');
      expect(details.assignedOfficerName, 'Insp. Farid');
      expect(details.assignedOfficerBadge, 'PDRM-4021');
    });

    test('AdminReportItem prefers scannedImageURL and falls back to imageURL when offline', () {
      final scannedReport = AdminReportItem.fromMap('doc-scanned', {
        'ID': 'ILL0011',
        'Type': 'Illegal Racing',
        'Status': 'Pending',
        'imageURL': 'data:image/jpeg;base64,ORIGINAL',
        'scannedImageURL': 'data:image/jpeg;base64,SCANNED',
      });

      expect(scannedReport.hasScannedImage, isTrue);
      expect(scannedReport.imageURL, 'data:image/jpeg;base64,ORIGINAL');
      expect(scannedReport.scannedImageURL, 'data:image/jpeg;base64,SCANNED');
      expect(scannedReport.adminDisplayImageUrl, 'data:image/jpeg;base64,SCANNED');

      final offlineReport = AdminReportItem.fromMap('doc-offline', {
        'ID': 'ILL0012',
        'Type': 'Gathering',
        'Status': 'Pending',
        'imageURL': 'data:image/jpeg;base64,ORIGINAL_ONLY',
      });

      expect(offlineReport.hasScannedImage, isFalse);
      expect(offlineReport.scannedImageURL, isEmpty);
      expect(offlineReport.adminDisplayImageUrl, 'data:image/jpeg;base64,ORIGINAL_ONLY');
    });

    test('AdminReportItem decouples assignedOfficer from lastActionBy', () {
      final unassignedWithAction = AdminReportItem.fromMap('doc-2', {
        'ID': 'GAT0005',
        'Type': 'Gathering',
        'Status': 'In Progress',
        'lastActionBy': 'Sjn. Amin',
        'lastActionBadge': 'PDRM-9001',
      });

      expect(unassignedWithAction.assignedOfficerUid, isEmpty);
      expect(unassignedWithAction.assignedOfficer, isEmpty);

      final assigned = AdminReportItem.fromMap('doc-3', {
        'ID': 'GAT0006',
        'Type': 'Gathering',
        'Status': 'Pending',
        'assignedOfficerUid': 'uid-officer-2',
        'assignedOfficerName': 'Insp. Aina',
        'assignedOfficerBadge': 'PDRM-2201',
      });

      expect(assigned.assignedOfficerUid, 'uid-officer-2');
      expect(assigned.assignedOfficer, 'Insp. Aina (PDRM-2201)');
      expect(matchesArchiveSearch(assigned, 'pdrm-2201'), isTrue);
      expect(matchesArchiveSearch(assigned, 'aina'), isTrue);
    });
  });
}
