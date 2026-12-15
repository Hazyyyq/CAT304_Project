import 'package:flutter_test/flutter_test.dart';
import 'package:xrempit/Models/police_case_status.dart';

void main() {
  group('parseCaseStatus', () {
    test('maps canonical and legacy Solved strings accurately', () {
      expect(parseCaseStatus('Pending'), CaseStatus.pending);
      expect(parseCaseStatus(' in progress '), CaseStatus.inProgress);
      expect(parseCaseStatus('UNRESOLVED'), CaseStatus.unresolved);
      expect(parseCaseStatus('Resolved'), CaseStatus.resolved);
      expect(parseCaseStatus('Solved'), CaseStatus.resolved);
      expect(parseCaseStatus(null), CaseStatus.pending);
      expect(parseCaseStatus('unknown'), CaseStatus.pending);
    });
  });

  group('isVisibleOnPublicMap', () {
    final now = DateTime(2026, 12, 11, 12, 0, 0);

    test('hides Resolved and legacy Solved reports immediately', () {
      expect(
        isVisibleOnPublicMap(
          status: 'Resolved',
          reportTime: now.subtract(const Duration(minutes: 5)),
          now: now,
        ),
        isFalse,
      );
      expect(
        isVisibleOnPublicMap(
          status: 'Solved',
          reportTime: now.subtract(const Duration(minutes: 5)),
          now: now,
        ),
        isFalse,
      );
    });

    test('shows Pending, In Progress, Unresolved under 24h and hides at >=24h', () {
      final under24h = now.subtract(const Duration(hours: 23, minutes: 59));
      final exact24h = now.subtract(const Duration(hours: 24));

      for (final s in ['Pending', 'In Progress', 'Unresolved']) {
        expect(
          isVisibleOnPublicMap(status: s, reportTime: under24h, now: now),
          isTrue,
        );
        expect(
          isVisibleOnPublicMap(status: s, reportTime: exact24h, now: now),
          isFalse,
        );
      }
    });

    test('treats null reportTime or slight future clock skew as visible', () {
      expect(
        isVisibleOnPublicMap(status: 'Pending', reportTime: null, now: now),
        isTrue,
      );
      expect(
        isVisibleOnPublicMap(
          status: 'Unresolved',
          reportTime: now.add(const Duration(minutes: 2)),
          now: now,
        ),
        isTrue,
      );
    });
  });

  group('policePriorityRank', () {
    test('orders active SOS first, then Pending, In Progress, Unresolved, Resolved', () {
      expect(policePriorityRank('Pending', 'SOS'), 0);
      expect(policePriorityRank('In Progress', 'SOS'), 0);
      expect(policePriorityRank('Pending', 'Illegal Racing'), 1);
      expect(policePriorityRank('In Progress', 'Illegal Racing'), 2);
      expect(policePriorityRank('Unresolved', 'Illegal Racing'), 3);
      expect(policePriorityRank('Resolved', 'SOS'), 4);
      expect(policePriorityRank('Solved', 'Illegal Racing'), 4);
    });
  });
}
