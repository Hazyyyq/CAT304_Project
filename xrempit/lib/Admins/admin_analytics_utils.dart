import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../Models/police_station.dart';
import '../Police/police_triage_utils.dart';
import '../Services/admin_audit_service.dart';
import '../Services/fetch_report_service.dart';
import '../Services/proximity_alert_service.dart';

enum AnalyticsDatePreset {
  allTime,
  today,
  last7Days,
  last30Days,
}

enum AnalyticsTrendGranularity {
  hourly,
  daily,
  weekly,
  monthly,
}

const String kUnassignedKpiSelection = '__unassigned__';
const double kWeeklyHotspotRadiusKm = 3.0;
const int kWeeklyHotspotMinSightings = 3;

const List<String> kAnalyticsCanonicalStatuses = [
  'Pending',
  'In Progress',
  'Resolved',
  'Unresolved',
];

class _KnownPenangArea {
  final String name;
  final LatLng center;

  const _KnownPenangArea(this.name, this.center);
}

const List<_KnownPenangArea> _kPenangAreas = [
  _KnownPenangArea('Gelugor / USM', LatLng(5.3560, 100.3010)),
  _KnownPenangArea('Sungai Dua', LatLng(5.3490, 100.2950)),
  _KnownPenangArea('Batu Uban', LatLng(5.3510, 100.3105)),
  _KnownPenangArea('Sungai Nibong', LatLng(5.3350, 100.2960)),
  _KnownPenangArea('Bukit Gambir', LatLng(5.3665, 100.2925)),
  _KnownPenangArea('Relau', LatLng(5.3325, 100.2735)),
  _KnownPenangArea('Bayan Baru', LatLng(5.3248, 100.2856)),
  _KnownPenangArea('Bayan Lepas', LatLng(5.2950, 100.2650)),
  _KnownPenangArea('Batu Maung', LatLng(5.2865, 100.2890)),
  _KnownPenangArea('Green Lane', LatLng(5.3885, 100.3045)),
  _KnownPenangArea('Jelutong', LatLng(5.3895, 100.3168)),
  _KnownPenangArea('George Town', LatLng(5.4141, 100.3288)),
  _KnownPenangArea('Gurney / Pulau Tikus', LatLng(5.4355, 100.3110)),
  _KnownPenangArea('Air Itam', LatLng(5.4015, 100.2780)),
  _KnownPenangArea('Paya Terubong', LatLng(5.3745, 100.2755)),
  _KnownPenangArea('Tanjung Tokong', LatLng(5.4596, 100.3072)),
  _KnownPenangArea('Tanjung Bungah', LatLng(5.4650, 100.2835)),
  _KnownPenangArea('Batu Ferringhi', LatLng(5.4745, 100.2495)),
  _KnownPenangArea('Balik Pulau', LatLng(5.3519, 100.2336)),
  _KnownPenangArea('Butterworth', LatLng(5.4244, 100.3831)),
  _KnownPenangArea('Seberang Jaya', LatLng(5.3965, 100.3995)),
  _KnownPenangArea('Perai', LatLng(5.3835, 100.3885)),
  _KnownPenangArea('Bukit Mertajam', LatLng(5.3679, 100.4328)),
  _KnownPenangArea('Kepala Batas', LatLng(5.5170, 100.4265)),
  _KnownPenangArea('Simpang Ampat', LatLng(5.2765, 100.4745)),
  _KnownPenangArea('Batu Kawan', LatLng(5.2395, 100.4395)),
  _KnownPenangArea('Jawi / Nibong Tebal', LatLng(5.2136, 100.4958)),
];

String normalizeAnalyticsStatus(String status) {
  final normalized = status.trim().toLowerCase();
  if (normalized == 'resolved' || normalized == 'solved') {
    return 'Resolved';
  }
  if (normalized == 'in progress') {
    return 'In Progress';
  }
  if (normalized == 'unresolved') {
    return 'Unresolved';
  }
  return 'Pending';
}

bool isReportUnassigned(AdminReportItem item) {
  return item.assignedOfficer.trim().isEmpty &&
      item.assignedOfficerUid.trim().isEmpty;
}

class AdminAnalyticsFilter {
  final AnalyticsDatePreset datePreset;
  final String? selectedKpi;
  final String? officerKey;

  const AdminAnalyticsFilter({
    this.datePreset = AnalyticsDatePreset.allTime,
    this.selectedKpi,
    this.officerKey,
  });

  String? get selectedStatus =>
      selectedKpi != null && selectedKpi != kUnassignedKpiSelection
          ? selectedKpi
          : null;

  bool get isUnassignedSelected => selectedKpi == kUnassignedKpiSelection;

  AdminAnalyticsFilter copyWith({
    AnalyticsDatePreset? datePreset,
    String? selectedKpi,
    bool clearSelectedKpi = false,
    String? officerKey,
    bool clearOfficer = false,
  }) {
    return AdminAnalyticsFilter(
      datePreset: datePreset ?? this.datePreset,
      selectedKpi:
          clearSelectedKpi ? null : (selectedKpi ?? this.selectedKpi),
      officerKey: clearOfficer ? null : (officerKey ?? this.officerKey),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AdminAnalyticsFilter &&
        other.datePreset == datePreset &&
        other.selectedKpi == selectedKpi &&
        other.officerKey == officerKey;
  }

  @override
  int get hashCode => Object.hash(datePreset, selectedKpi, officerKey);
}

class AnalyticsTrendBucket {
  final String label;
  final String tooltipLabel;
  final int incoming;
  final int resolved;
  final int unresolved;

  const AnalyticsTrendBucket({
    required this.label,
    required this.tooltipLabel,
    required this.incoming,
    required this.resolved,
    required this.unresolved,
  });
}

class OfficerWorkloadRow {
  final String officerLabel;
  final int total;
  final int pending;
  final int inProgress;
  final int resolved;
  final int unresolved;

  const OfficerWorkloadRow({
    required this.officerLabel,
    required this.total,
    required this.pending,
    required this.inProgress,
    required this.resolved,
    required this.unresolved,
  });

  int get activeCount => pending + inProgress;
}

class WeeklyHotspotZone {
  final String areaName;
  final int sightingCount;
  final LatLng center;

  const WeeklyHotspotZone({
    required this.areaName,
    required this.sightingCount,
    required this.center,
  });
}

class AdminAnalyticsSummary {
  final List<AdminReportItem> baseFilteredReports;
  final List<AdminReportItem> exportReports;
  final int total;
  final int pending;
  final int inProgress;
  final int resolved;
  final int unresolved;
  final int unassignedCount;
  final double resolutionRate;
  final Duration? avgResolutionDuration;
  final int resolvedWithTimingCount;
  final AnalyticsTrendGranularity trendGranularity;
  final List<AnalyticsTrendBucket> trendBuckets;
  final List<OfficerWorkloadRow> officerWorkload;
  final List<WeeklyHotspotZone> weeklyHotspots;
  final DateTime weeklyWindowStart;
  final DateTime weeklyWindowEnd;
  final List<String> availableOfficers;

  const AdminAnalyticsSummary({
    required this.baseFilteredReports,
    required this.exportReports,
    required this.total,
    required this.pending,
    required this.inProgress,
    required this.resolved,
    required this.unresolved,
    required this.unassignedCount,
    required this.resolutionRate,
    required this.avgResolutionDuration,
    required this.resolvedWithTimingCount,
    required this.trendGranularity,
    required this.trendBuckets,
    required this.officerWorkload,
    required this.weeklyHotspots,
    required this.weeklyWindowStart,
    required this.weeklyWindowEnd,
    required this.availableOfficers,
  });
}

DateTime _startOfDay(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

DateTime _endOfDay(DateTime dt) =>
    DateTime(dt.year, dt.month, dt.day, 23, 59, 59, 999);

({DateTime? start, DateTime? end}) resolveAnalyticsDateWindow(
  AnalyticsDatePreset preset, {
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  switch (preset) {
    case AnalyticsDatePreset.allTime:
      return (start: null, end: null);
    case AnalyticsDatePreset.today:
      return (start: _startOfDay(current), end: _endOfDay(current));
    case AnalyticsDatePreset.last7Days:
      final startDay = _startOfDay(current.subtract(const Duration(days: 6)));
      return (start: startDay, end: _endOfDay(current));
    case AnalyticsDatePreset.last30Days:
      final startDay = _startOfDay(current.subtract(const Duration(days: 29)));
      return (start: startDay, end: _endOfDay(current));
  }
}

bool _matchesDateWindow(
  AdminReportItem item,
  ({DateTime? start, DateTime? end}) window,
) {
  if (window.start == null && window.end == null) return true;
  if (!item.hasServerTime) return false;
  if (window.start != null && item.timestamp.isBefore(window.start!)) {
    return false;
  }
  if (window.end != null && item.timestamp.isAfter(window.end!)) {
    return false;
  }
  return true;
}

String _resolveCanonicalOfficerLabel(
  AdminReportItem item,
  Map<String, String> uidToLabel,
  Map<String, String> badgeToLabel,
) {
  final uid = item.assignedOfficerUid.trim();
  if (uid.isNotEmpty) {
    final mapped = uidToLabel[uid];
    if (mapped != null && mapped.isNotEmpty) {
      return mapped;
    }
  }
  final badge = item.assignedOfficerBadge.trim().toLowerCase();
  if (badge.isNotEmpty) {
    final mapped = badgeToLabel[badge];
    if (mapped != null && mapped.isNotEmpty) {
      return mapped;
    }
  }
  return item.assignedOfficer.trim();
}

bool _matchesOfficerFilter(
  AdminReportItem item,
  String? officerKey,
  Map<String, String> uidToLabel,
  Map<String, String> badgeToLabel,
) {
  if (officerKey == null || officerKey.isEmpty) return true;
  return _resolveCanonicalOfficerLabel(item, uidToLabel, badgeToLabel) ==
      officerKey;
}

AdminAnalyticsSummary computeAdminAnalytics(
  List<AdminReportItem> allReports,
  AdminAnalyticsFilter filter, {
  List<RegisteredOfficer> registeredOfficers = const [],
  List<String> registeredOfficerLabels = const [],
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  final window = resolveAnalyticsDateWindow(filter.datePreset, now: current);

  final uidToLabel = <String, String>{};
  final badgeToLabel = <String, String>{};
  final officerSet = <String>{};
  for (final officer in registeredOfficers) {
    final label = officer.displayLabel.trim();
    if (label.isEmpty) continue;
    officerSet.add(label);
    if (officer.uid.trim().isNotEmpty) {
      uidToLabel[officer.uid.trim()] = label;
    }
    if (officer.badgeNumber.trim().isNotEmpty) {
      badgeToLabel[officer.badgeNumber.trim().toLowerCase()] = label;
    }
  }
  for (final label in registeredOfficerLabels) {
    final clean = label.trim();
    if (clean.isNotEmpty) {
      officerSet.add(clean);
    }
  }
  for (final item in allReports) {
    final label = _resolveCanonicalOfficerLabel(item, uidToLabel, badgeToLabel);
    if (label.isNotEmpty) {
      officerSet.add(label);
    }
  }
  final availableOfficers = officerSet.toList()..sort();

  final baseFiltered = <AdminReportItem>[];
  int pending = 0;
  int inProgress = 0;
  int resolved = 0;
  int unresolved = 0;
  int unassignedCount = 0;

  for (final item in allReports) {
    if (!_matchesDateWindow(item, window)) continue;
    if (!_matchesOfficerFilter(
      item,
      filter.officerKey,
      uidToLabel,
      badgeToLabel,
    )) {
      continue;
    }

    baseFiltered.add(item);
    switch (normalizeAnalyticsStatus(item.status)) {
      case 'Pending':
        pending++;
      case 'In Progress':
        inProgress++;
      case 'Resolved':
        resolved++;
      case 'Unresolved':
        unresolved++;
    }
    if (isReportUnassigned(item)) unassignedCount++;
  }

  final total = baseFiltered.length;
  final resolutionRate = total == 0 ? 0.0 : (resolved / total) * 100.0;

  final exportReports = filter.selectedKpi == null
      ? List<AdminReportItem>.from(baseFiltered)
      : (filter.isUnassignedSelected
          ? baseFiltered.where(isReportUnassigned).toList()
          : baseFiltered
              .where(
                (item) =>
                    normalizeAnalyticsStatus(item.status) ==
                    filter.selectedStatus,
              )
              .toList());
  exportReports.sort((a, b) => b.timestamp.compareTo(a.timestamp));

  int resolutionDurationMs = 0;
  int resolvedWithTimingCount = 0;
  for (final item in baseFiltered) {
    if (normalizeAnalyticsStatus(item.status) != 'Resolved') continue;
    if (!item.hasServerTime || item.updatedAt == null) continue;
    final diff = item.updatedAt!.difference(item.timestamp);
    if (diff.isNegative) continue;
    resolutionDurationMs += diff.inMilliseconds;
    resolvedWithTimingCount++;
  }
  final avgResolutionDuration = resolvedWithTimingCount == 0
      ? null
      : Duration(
          milliseconds: (resolutionDurationMs / resolvedWithTimingCount).round(),
        );

  final trend = _buildTrendBuckets(
    baseFiltered,
    preset: filter.datePreset,
    window: window,
    now: current,
  );
  final workload = _buildOfficerWorkload(
    baseFiltered,
    allOfficerLabels: availableOfficers,
    uidToLabel: uidToLabel,
    badgeToLabel: badgeToLabel,
    selectedOfficerKey: filter.officerKey,
  );

  final weeklyEnd = _endOfDay(current);
  final weeklyStart = _startOfDay(current.subtract(const Duration(days: 6)));
  final weeklyHotspots = _buildWeeklyHotspots(
    allReports,
    windowStart: weeklyStart,
    windowEnd: weeklyEnd,
  );

  return AdminAnalyticsSummary(
    baseFilteredReports: baseFiltered,
    exportReports: exportReports,
    total: total,
    pending: pending,
    inProgress: inProgress,
    resolved: resolved,
    unresolved: unresolved,
    unassignedCount: unassignedCount,
    resolutionRate: resolutionRate,
    avgResolutionDuration: avgResolutionDuration,
    resolvedWithTimingCount: resolvedWithTimingCount,
    trendGranularity: trend.granularity,
    trendBuckets: trend.buckets,
    officerWorkload: workload,
    weeklyHotspots: weeklyHotspots,
    weeklyWindowStart: weeklyStart,
    weeklyWindowEnd: weeklyEnd,
    availableOfficers: availableOfficers,
  );
}

({
  AnalyticsTrendGranularity granularity,
  List<AnalyticsTrendBucket> buckets,
}) _buildTrendBuckets(
  List<AdminReportItem> reports, {
  required AnalyticsDatePreset preset,
  required ({DateTime? start, DateTime? end}) window,
  required DateTime now,
}) {
  final timedReports = reports.where((r) => r.hasServerTime).toList();

  if (preset == AnalyticsDatePreset.today) {
    final dayStart = _startOfDay(now);
    final incoming = List<int>.filled(6, 0);
    final resolved = List<int>.filled(6, 0);
    final unresolved = List<int>.filled(6, 0);

    for (final item in timedReports) {
      final slot = (item.timestamp.hour ~/ 4).clamp(0, 5);
      incoming[slot]++;
      final st = normalizeAnalyticsStatus(item.status);
      if (st == 'Resolved') {
        final resolvedTime = item.updatedAt ?? item.timestamp;
        final rSlot = _startOfDay(resolvedTime) == dayStart
            ? (resolvedTime.hour ~/ 4).clamp(0, 5)
            : slot;
        resolved[rSlot]++;
      } else if (st == 'Unresolved') {
        final unresTime = item.updatedAt ?? item.timestamp;
        final uSlot = _startOfDay(unresTime) == dayStart
            ? (unresTime.hour ~/ 4).clamp(0, 5)
            : slot;
        unresolved[uSlot]++;
      }
    }

    const labels = ['00h', '04h', '08h', '12h', '16h', '20h'];
    const ranges = [
      '00:00–03:59',
      '04:00–07:59',
      '08:00–11:59',
      '12:00–15:59',
      '16:00–19:59',
      '20:00–23:59',
    ];
    return (
      granularity: AnalyticsTrendGranularity.hourly,
      buckets: List.generate(
        6,
        (i) => AnalyticsTrendBucket(
          label: labels[i],
          tooltipLabel: ranges[i],
          incoming: incoming[i],
          resolved: resolved[i],
          unresolved: unresolved[i],
        ),
      ),
    );
  }

  DateTime rangeStart;
  DateTime rangeEnd;
  if (window.start != null && window.end != null) {
    rangeStart = _startOfDay(window.start!);
    rangeEnd = _startOfDay(window.end!);
  } else if (timedReports.isNotEmpty) {
    DateTime minDt = timedReports.first.timestamp;
    DateTime maxDt = timedReports.first.timestamp;
    for (final item in timedReports) {
      if (item.timestamp.isBefore(minDt)) minDt = item.timestamp;
      if (item.timestamp.isAfter(maxDt)) maxDt = item.timestamp;
    }
    rangeStart = _startOfDay(minDt);
    rangeEnd = _startOfDay(maxDt);
  } else {
    rangeEnd = _startOfDay(now);
    rangeStart = rangeEnd.subtract(const Duration(days: 6));
  }

  final spanDays = rangeEnd.difference(rangeStart).inDays + 1;

  if (preset == AnalyticsDatePreset.last7Days ||
      (preset == AnalyticsDatePreset.allTime && spanDays <= 14)) {
    final bucketCount = spanDays.clamp(1, 14);
    final incoming = List<int>.filled(bucketCount, 0);
    final resolved = List<int>.filled(bucketCount, 0);
    final unresolved = List<int>.filled(bucketCount, 0);
    final dayFormat = DateFormat('d MMM');

    for (final item in timedReports) {
      final idx = _startOfDay(item.timestamp).difference(rangeStart).inDays;
      if (idx >= 0 && idx < bucketCount) {
        incoming[idx]++;
      }
      final st = normalizeAnalyticsStatus(item.status);
      if (st == 'Resolved') {
        final rIdx = _startOfDay(item.updatedAt ?? item.timestamp)
            .difference(rangeStart)
            .inDays;
        if (rIdx >= 0 && rIdx < bucketCount) {
          resolved[rIdx]++;
        } else if (idx >= 0 && idx < bucketCount) {
          resolved[idx]++;
        }
      } else if (st == 'Unresolved') {
        final uIdx = _startOfDay(item.updatedAt ?? item.timestamp)
            .difference(rangeStart)
            .inDays;
        if (uIdx >= 0 && uIdx < bucketCount) {
          unresolved[uIdx]++;
        } else if (idx >= 0 && idx < bucketCount) {
          unresolved[idx]++;
        }
      }
    }

    return (
      granularity: AnalyticsTrendGranularity.daily,
      buckets: List.generate(bucketCount, (i) {
        final date = rangeStart.add(Duration(days: i));
        return AnalyticsTrendBucket(
          label: dayFormat.format(date),
          tooltipLabel: DateFormat('EEE, dd MMM yyyy').format(date),
          incoming: incoming[i],
          resolved: resolved[i],
          unresolved: unresolved[i],
        );
      }),
    );
  }

  if (preset == AnalyticsDatePreset.last30Days || spanDays <= 90) {
    final weekCount = ((spanDays + 6) ~/ 7).clamp(1, 13);
    final incoming = List<int>.filled(weekCount, 0);
    final resolved = List<int>.filled(weekCount, 0);
    final unresolved = List<int>.filled(weekCount, 0);
    final shortFmt = DateFormat('d MMM');

    for (final item in timedReports) {
      final idx =
          _startOfDay(item.timestamp).difference(rangeStart).inDays ~/ 7;
      if (idx >= 0 && idx < weekCount) {
        incoming[idx]++;
      }
      final st = normalizeAnalyticsStatus(item.status);
      if (st == 'Resolved') {
        final rIdx = _startOfDay(item.updatedAt ?? item.timestamp)
                .difference(rangeStart)
                .inDays ~/
            7;
        if (rIdx >= 0 && rIdx < weekCount) {
          resolved[rIdx]++;
        } else if (idx >= 0 && idx < weekCount) {
          resolved[idx]++;
        }
      } else if (st == 'Unresolved') {
        final uIdx = _startOfDay(item.updatedAt ?? item.timestamp)
                .difference(rangeStart)
                .inDays ~/
            7;
        if (uIdx >= 0 && uIdx < weekCount) {
          unresolved[uIdx]++;
        } else if (idx >= 0 && idx < weekCount) {
          unresolved[idx]++;
        }
      }
    }

    return (
      granularity: AnalyticsTrendGranularity.weekly,
      buckets: List.generate(weekCount, (i) {
        final wkStart = rangeStart.add(Duration(days: i * 7));
        final wkEnd = wkStart.add(const Duration(days: 6));
        final clampedEnd = wkEnd.isAfter(rangeEnd) ? rangeEnd : wkEnd;
        return AnalyticsTrendBucket(
          label: shortFmt.format(wkStart),
          tooltipLabel:
              '${shortFmt.format(wkStart)} – ${shortFmt.format(clampedEnd)}',
          incoming: incoming[i],
          resolved: resolved[i],
          unresolved: unresolved[i],
        );
      }),
    );
  }

  final months = <DateTime>[];
  DateTime cursor = DateTime(rangeStart.year, rangeStart.month);
  final endMonth = DateTime(rangeEnd.year, rangeEnd.month);
  while (!cursor.isAfter(endMonth) && months.length < 12) {
    months.add(cursor);
    cursor = DateTime(cursor.year, cursor.month + 1);
  }
  if (months.isEmpty) {
    months.add(DateTime(now.year, now.month));
  }

  final monthIndex = <String, int>{};
  for (int i = 0; i < months.length; i++) {
    monthIndex['${months[i].year}-${months[i].month}'] = i;
  }
  final incoming = List<int>.filled(months.length, 0);
  final resolved = List<int>.filled(months.length, 0);
  final unresolved = List<int>.filled(months.length, 0);

  for (final item in timedReports) {
    final key = '${item.timestamp.year}-${item.timestamp.month}';
    final idx = monthIndex[key];
    if (idx != null) incoming[idx]++;
    final st = normalizeAnalyticsStatus(item.status);
    if (st == 'Resolved') {
      final resolvedDt = item.updatedAt ?? item.timestamp;
      final rKey = '${resolvedDt.year}-${resolvedDt.month}';
      final rIdx = monthIndex[rKey] ?? idx;
      if (rIdx != null) resolved[rIdx]++;
    } else if (st == 'Unresolved') {
      final unresDt = item.updatedAt ?? item.timestamp;
      final uKey = '${unresDt.year}-${unresDt.month}';
      final uIdx = monthIndex[uKey] ?? idx;
      if (uIdx != null) unresolved[uIdx]++;
    }
  }

  final monthFmt = DateFormat('MMM yy');
  return (
    granularity: AnalyticsTrendGranularity.monthly,
    buckets: List.generate(months.length, (i) {
      return AnalyticsTrendBucket(
        label: monthFmt.format(months[i]),
        tooltipLabel: DateFormat('MMMM yyyy').format(months[i]),
        incoming: incoming[i],
        resolved: resolved[i],
        unresolved: unresolved[i],
      );
    }),
  );
}

List<OfficerWorkloadRow> _buildOfficerWorkload(
  List<AdminReportItem> reports, {
  List<String> allOfficerLabels = const [],
  Map<String, String> uidToLabel = const {},
  Map<String, String> badgeToLabel = const {},
  String? selectedOfficerKey,
}) {
  final buckets = <String, ({
    int pending,
    int inProgress,
    int resolved,
    int unresolved,
  })>{};

  for (final label in allOfficerLabels) {
    final clean = label.trim();
    if (clean.isEmpty) continue;
    if (selectedOfficerKey != null &&
        selectedOfficerKey.isNotEmpty &&
        clean != selectedOfficerKey) {
      continue;
    }
    buckets[clean] = (pending: 0, inProgress: 0, resolved: 0, unresolved: 0);
  }

  for (final item in reports) {
    if (isReportUnassigned(item)) continue;
    final key = _resolveCanonicalOfficerLabel(item, uidToLabel, badgeToLabel);
    if (key.isEmpty) continue;

    final cur = buckets[key] ??
        (pending: 0, inProgress: 0, resolved: 0, unresolved: 0);
    final st = normalizeAnalyticsStatus(item.status);
    buckets[key] = (
      pending: cur.pending + (st == 'Pending' ? 1 : 0),
      inProgress: cur.inProgress + (st == 'In Progress' ? 1 : 0),
      resolved: cur.resolved + (st == 'Resolved' ? 1 : 0),
      unresolved: cur.unresolved + (st == 'Unresolved' ? 1 : 0),
    );
  }

  final rows = buckets.entries.map((entry) {
    final v = entry.value;
    return OfficerWorkloadRow(
      officerLabel: entry.key,
      total: v.pending + v.inProgress + v.resolved + v.unresolved,
      pending: v.pending,
      inProgress: v.inProgress,
      resolved: v.resolved,
      unresolved: v.unresolved,
    );
  }).toList();

  rows.sort((a, b) {
    final activeCmp = b.activeCount.compareTo(a.activeCount);
    if (activeCmp != 0) return activeCmp;
    final totalCmp = b.total.compareTo(a.total);
    if (totalCmp != 0) return totalCmp;
    return a.officerLabel.compareTo(b.officerLabel);
  });

  return rows;
}

String resolveHotspotAreaName(LatLng center) {
  _KnownPenangArea? nearestArea;
  double nearestAreaDist = double.infinity;
  for (final area in _kPenangAreas) {
    final dist = ProximityAlertService.calculateHaversineDistanceKm(
      center,
      area.center,
    );
    if (dist < nearestAreaDist) {
      nearestAreaDist = dist;
      nearestArea = area;
    }
  }
  if (nearestArea != null && nearestAreaDist <= 5.0) {
    return nearestArea.name;
  }

  final nearestStation = findNearestPoliceStation(center);
  final stationDist = ProximityAlertService.calculateHaversineDistanceKm(
    center,
    nearestStation.coordinates,
  );
  if (stationDist <= 12.0) {
    return nearestStation.district;
  }

  return 'Area (${center.latitude.toStringAsFixed(2)}, ${center.longitude.toStringAsFixed(2)})';
}

List<WeeklyHotspotZone> _buildWeeklyHotspots(
  List<AdminReportItem> allReports, {
  required DateTime windowStart,
  required DateTime windowEnd,
}) {
  final weeklyGeoReports = allReports.where((item) {
    if (!item.hasServerTime) return false;
    if (item.timestamp.isBefore(windowStart) ||
        item.timestamp.isAfter(windowEnd)) {
      return false;
    }
    return hasValidGeoPoint(item.geoPoint);
  }).toList();

  if (weeklyGeoReports.length < kWeeklyHotspotMinSightings) {
    return const [];
  }

  final visited = List<bool>.filled(weeklyGeoReports.length, false);
  final zones = <WeeklyHotspotZone>[];

  for (int i = 0; i < weeklyGeoReports.length; i++) {
    if (visited[i]) continue;
    visited[i] = true;

    final queue = <int>[i];
    final clusterIndices = <int>[];

    while (queue.isNotEmpty) {
      final currentIdx = queue.removeLast();
      clusterIndices.add(currentIdx);
      final currentGeo = weeklyGeoReports[currentIdx].geoPoint!;
      final currentPt = LatLng(currentGeo.latitude, currentGeo.longitude);

      for (int j = 0; j < weeklyGeoReports.length; j++) {
        if (visited[j]) continue;
        final otherGeo = weeklyGeoReports[j].geoPoint!;
        final otherPt = LatLng(otherGeo.latitude, otherGeo.longitude);
        final distKm = ProximityAlertService.calculateHaversineDistanceKm(
          currentPt,
          otherPt,
        );
        if (distKm <= kWeeklyHotspotRadiusKm) {
          visited[j] = true;
          queue.add(j);
        }
      }
    }

    if (clusterIndices.length < kWeeklyHotspotMinSightings) continue;

    double sumLat = 0;
    double sumLng = 0;
    for (final idx in clusterIndices) {
      final item = weeklyGeoReports[idx];
      sumLat += item.geoPoint!.latitude;
      sumLng += item.geoPoint!.longitude;
    }
    final center = LatLng(
      sumLat / clusterIndices.length,
      sumLng / clusterIndices.length,
    );

    zones.add(
      WeeklyHotspotZone(
        areaName: resolveHotspotAreaName(center),
        sightingCount: clusterIndices.length,
        center: center,
      ),
    );
  }

  zones.sort((a, b) {
    final cmp = b.sightingCount.compareTo(a.sightingCount);
    if (cmp != 0) return cmp;
    return a.areaName.compareTo(b.areaName);
  });

  return zones.take(5).toList();
}

String formatAnalyticsDuration(Duration? duration) {
  if (duration == null) return 'N/A';
  final totalMinutes = duration.inMinutes;
  if (totalMinutes < 1) return '< 1m';
  if (totalMinutes < 60) return '${totalMinutes}m';
  final hours = duration.inHours;
  final mins = totalMinutes % 60;
  if (hours < 24) {
    return mins == 0 ? '${hours}h' : '${hours}h ${mins}m';
  }
  final days = duration.inDays;
  final remHours = hours % 24;
  return remHours == 0 ? '${days}d' : '${days}d ${remHours}h';
}

String _csvEscape(String value) {
  final clean = value.replaceAll('\r\n', ' ').replaceAll('\n', ' ');
  if (clean.contains(',') || clean.contains('"') || clean.contains('\r')) {
    return '"${clean.replaceAll('"', '""')}"';
  }
  return clean;
}

String buildFilteredReportsCsv(List<AdminReportItem> reports) {
  final buffer = StringBuffer();
  buffer.writeln(
    'Case ID,Type,Status,Submitted,Location,Reporter,Assigned Officer,Updated At,Description',
  );
  final fmt = DateFormat('yyyy-MM-dd HH:mm');
  for (final item in reports) {
    final row = [
      item.reportId,
      item.type,
      normalizeAnalyticsStatus(item.status),
      item.hasServerTime ? fmt.format(item.timestamp) : 'N/A',
      item.location.trim().isEmpty ? 'N/A' : item.location.trim(),
      item.username.trim().isEmpty ? 'Unknown' : item.username.trim(),
      isReportUnassigned(item) ? 'Unassigned' : item.assignedOfficer.trim(),
      item.updatedAt != null ? fmt.format(item.updatedAt!) : 'N/A',
      item.description.trim(),
    ].map(_csvEscape).join(',');
    buffer.writeln(row);
  }
  return buffer.toString();
}
