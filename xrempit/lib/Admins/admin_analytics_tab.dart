import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Components/smooth_motion.dart';
import '../Services/admin_audit_service.dart';
import '../Services/csv_export_service.dart';
import '../Services/fetch_report_service.dart';
import '../Theme/app_theme.dart';
import 'admin_analytics_charts.dart';
import 'admin_analytics_utils.dart';

class AdminAnalyticsTab extends StatefulWidget {
  final List<AdminReportItem> reports;
  final DateTime? nowOverride;
  final Future<List<RegisteredOfficer>> Function()? officersLoader;
  final Future<CsvExportResult> Function(String filename, String csv)?
      onExportCsv;

  const AdminAnalyticsTab({
    super.key,
    required this.reports,
    this.nowOverride,
    this.officersLoader,
    this.onExportCsv,
  });

  @override
  State<AdminAnalyticsTab> createState() => _AdminAnalyticsTabState();
}

class _AdminAnalyticsTabState extends State<AdminAnalyticsTab> {
  AdminAnalyticsFilter _filter = const AdminAnalyticsFilter();
  late AdminAnalyticsSummary _summary;
  List<RegisteredOfficer> _registeredOfficers = const [];
  bool _exportingCsv = false;

  @override
  void initState() {
    super.initState();
    _summary = _computeSummary();
    _loadRegisteredOfficers();
  }

  Future<void> _loadRegisteredOfficers() async {
    if (widget.officersLoader == null && Firebase.apps.isEmpty) return;
    try {
      final officers = widget.officersLoader != null
          ? await widget.officersLoader!()
          : await fetchRegisteredOfficers();
      if (!mounted) return;
      setState(() {
        _registeredOfficers = officers;
        _summary = _computeSummary();
      });
    } catch (_) {
      // Keep report-derived officer list if directory read fails.
    }
  }

  @override
  void didUpdateWidget(covariant AdminAnalyticsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.reports, oldWidget.reports) ||
        widget.reports.length != oldWidget.reports.length ||
        widget.nowOverride != oldWidget.nowOverride) {
      _summary = _computeSummary();
    }
  }

  AdminAnalyticsSummary _computeSummary() {
    return computeAdminAnalytics(
      widget.reports,
      _filter,
      registeredOfficers: _registeredOfficers,
      now: widget.nowOverride,
    );
  }

  void _updateFilter(AdminAnalyticsFilter next) {
    if (next == _filter) return;
    setState(() {
      _filter = next;
      _summary = _computeSummary();
    });
  }

  void _toggleKpiSelection(String kpiKey) {
    final isAlreadySelected = _filter.selectedKpi == kpiKey;
    _updateFilter(
      isAlreadySelected
          ? _filter.copyWith(clearSelectedKpi: true)
          : _filter.copyWith(selectedKpi: kpiKey),
    );
  }

  Future<void> _handleExportCsv() async {
    if (_exportingCsv) return;
    final messenger = ScaffoldMessenger.of(context);
    if (_summary.exportReports.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No cases available to export.')),
      );
      return;
    }

    setState(() => _exportingCsv = true);
    try {
      final now = widget.nowOverride ?? DateTime.now();
      final filename =
          'xrempit_cases_${DateFormat('yyyyMMdd_HHmm').format(now)}.csv';
      final csv = buildFilteredReportsCsv(_summary.exportReports);
      final result = widget.onExportCsv != null
          ? await widget.onExportCsv!(filename, csv)
          : await exportCsvReport(filename: filename, csvContent: csv);
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(result.message)));
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Failed to export CSV: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _exportingCsv = false);
      }
    }
  }

  String _datePresetLabel(AnalyticsDatePreset preset) {
    switch (preset) {
      case AnalyticsDatePreset.allTime:
        return 'All Time';
      case AnalyticsDatePreset.today:
        return 'Today';
      case AnalyticsDatePreset.last7Days:
        return 'Last 7 Days';
      case AnalyticsDatePreset.last30Days:
        return 'Last 30 Days';
    }
  }

  Widget _buildFilterPanel(
    ThemeData theme,
    XRempitStatusColors statusColors,
  ) {
    final isDark = theme.brightness == Brightness.dark;
    final officerOptions = <DropdownMenuItem<String?>>[
      const DropdownMenuItem<String?>(
        value: null,
        child: Text('All Officers', overflow: TextOverflow.ellipsis),
      ),
      ..._summary.availableOfficers.map(
        (officer) => DropdownMenuItem<String?>(
          value: officer,
          child: Text(officer, overflow: TextOverflow.ellipsis),
        ),
      ),
    ];

    final effectiveOfficerValue = _filter.officerKey == null ||
            _summary.availableOfficers.contains(_filter.officerKey)
        ? _filter.officerKey
        : null;

    final dateChips = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: AnalyticsDatePreset.values.map((preset) {
          final selected = _filter.datePreset == preset;
          final accent = theme.colorScheme.secondary;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(_datePresetLabel(preset)),
              selected: selected,
              showCheckmark: false,
              backgroundColor: statusColors.inputFill,
              selectedColor: accent.withValues(alpha: isDark ? 0.22 : 0.14),
              labelStyle: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? accent : theme.colorScheme.onSurface,
              ),
              side: BorderSide(
                color: selected
                    ? accent.withValues(alpha: 0.65)
                    : statusColors.cardBorder,
              ),
              onSelected: (_) {
                _updateFilter(_filter.copyWith(datePreset: preset));
              },
            ),
          );
        }).toList(),
      ),
    );

    final officerDropdown = SizedBox(
      width: 220,
      child: DropdownButtonFormField<String?>(
        initialValue: effectiveOfficerValue,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Officer',
          isDense: true,
          contentPadding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
        ),
        items: officerOptions,
        onChanged: (val) {
          _updateFilter(
            val == null
                ? _filter.copyWith(clearOfficer: true)
                : _filter.copyWith(
                    officerKey: val,
                    clearSelectedKpi: _filter.isUnassignedSelected,
                  ),
          );
        },
      ),
    );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.analytics_outlined,
                  size: 20,
                  color: theme.colorScheme.secondary,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Analytics & Statistics',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: _exportingCsv ? null : _handleExportCsv,
                  icon: const Icon(Icons.download_outlined, size: 17),
                  label: Text(_exportingCsv ? 'Exporting...' : 'Export CSV'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= 660) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: dateChips),
                      const SizedBox(width: 12),
                      officerDropdown,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    dateChips,
                    const SizedBox(height: 10),
                    officerDropdown,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKpiSection(
    ThemeData theme,
    XRempitStatusColors statusColors,
  ) {
    final total = _summary.total;
    String share(int count) {
      if (total == 0) return '0% of total';
      return '${(count * 100 / total).toStringAsFixed(0)}% of total';
    }

    final cards = [
      _KpiCardData(
        label: 'Total Cases',
        value: '$total',
        subtitle: '${_summary.resolutionRate.toStringAsFixed(0)}% resolved',
        icon: Icons.folder_copy_outlined,
        accent: theme.colorScheme.secondary,
        selected: _filter.selectedKpi == null,
        onTap: () => _updateFilter(_filter.copyWith(clearSelectedKpi: true)),
      ),
      _KpiCardData(
        label: 'Pending',
        value: '${_summary.pending}',
        subtitle: share(_summary.pending),
        icon: Icons.schedule_outlined,
        accent: statusColors.pending,
        selected: _filter.selectedKpi == 'Pending',
        onTap: () => _toggleKpiSelection('Pending'),
      ),
      _KpiCardData(
        label: 'In Progress',
        value: '${_summary.inProgress}',
        subtitle: share(_summary.inProgress),
        icon: Icons.autorenew_outlined,
        accent: statusColors.inProgress,
        selected: _filter.selectedKpi == 'In Progress',
        onTap: () => _toggleKpiSelection('In Progress'),
      ),
      _KpiCardData(
        label: 'Resolved',
        value: '${_summary.resolved}',
        subtitle: share(_summary.resolved),
        icon: Icons.check_circle_outline,
        accent: statusColors.solved,
        selected: _filter.selectedKpi == 'Resolved',
        onTap: () => _toggleKpiSelection('Resolved'),
      ),
      _KpiCardData(
        label: 'Unresolved',
        value: '${_summary.unresolved}',
        subtitle: share(_summary.unresolved),
        icon: Icons.cancel_outlined,
        accent: statusColors.unresolved,
        selected: _filter.selectedKpi == 'Unresolved',
        onTap: () => _toggleKpiSelection('Unresolved'),
      ),
      _KpiCardData(
        label: 'Unassigned',
        value: '${_summary.unassignedCount}',
        subtitle: _summary.unassignedCount == 0
            ? 'All assigned'
            : 'Awaiting officer',
        icon: Icons.person_off_outlined,
        accent: theme.colorScheme.primary,
        selected: _filter.isUnassignedSelected,
        onTap: () => _toggleKpiSelection(kUnassignedKpiSelection),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 780 ? 3 : 2;
            const spacing = 10.0;
            final cardWidth =
                (constraints.maxWidth - spacing * (cols - 1)) / cols;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: cards.map((card) {
                return SizedBox(
                  width: cardWidth,
                  child: _KpiMetricCard(data: card),
                );
              }).toList(),
            );
          },
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final resolutionTile = _SecondaryMetricTile(
              icon: Icons.verified_outlined,
              label: 'Resolution Rate',
              value: '${_summary.resolutionRate.toStringAsFixed(1)}%',
              detail: '${_summary.resolved} of $total cases resolved',
              accent: statusColors.solved,
            );
            final avgTimeTile = _SecondaryMetricTile(
              icon: Icons.timer_outlined,
              label: 'Avg. Resolution Time',
              value: formatAnalyticsDuration(_summary.avgResolutionDuration),
              detail: _summary.resolvedWithTimingCount > 0
                  ? 'From ${_summary.resolvedWithTimingCount} timed resolved case(s)'
                  : 'Requires submission & update timestamps',
              accent: theme.colorScheme.secondary,
            );

            if (constraints.maxWidth >= 600) {
              return Row(
                children: [
                  Expanded(child: resolutionTile),
                  const SizedBox(width: 10),
                  Expanded(child: avgTimeTile),
                ],
              );
            }
            return Column(
              children: [
                resolutionTile,
                const SizedBox(height: 8),
                avgTimeTile,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildChartsSection(
    ThemeData theme,
    XRempitStatusColors statusColors,
  ) {
    final statusCard = _AnalyticsSectionCard(
      title: 'Status Distribution',
      subtitle: 'Breakdown by case status',
      child: StatusDistributionChart(
        pending: _summary.pending,
        inProgress: _summary.inProgress,
        resolved: _summary.resolved,
        unresolved: _summary.unresolved,
        selectedStatus: _filter.selectedStatus,
        onSelectStatus: (status) {
          _updateFilter(
            status == null
                ? _filter.copyWith(clearSelectedKpi: true)
                : _filter.copyWith(selectedKpi: status),
          );
        },
      ),
    );

    final trendCard = _AnalyticsSectionCard(
      title: 'Case Volume Trend',
      subtitle:
          '${_datePresetLabel(_filter.datePreset)} · Incoming, resolved & unresolved',
      child: CaseVolumeTrendChart(
        buckets: _summary.trendBuckets,
        granularity: _summary.trendGranularity,
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 840) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 310),
                  child: statusCard,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 7,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 310),
                  child: trendCard,
                ),
              ),
            ],
          );
        }
        return Column(
          children: [
            statusCard,
            const SizedBox(height: 14),
            trendCard,
          ],
        );
      },
    );
  }

  Widget _buildToolsSection(
    ThemeData theme,
    XRempitStatusColors statusColors,
  ) {
    final workloadCard = _AnalyticsSectionCard(
      title: 'Officer Workload Breakdown',
      child: _summary.officerWorkload.isEmpty
          ? _AnalyticsEmptyNote(
              icon: Icons.local_police_outlined,
              text: 'No assigned officer caseload yet.',
              color: statusColors.mutedText,
            )
          : LayoutBuilder(
              builder: (context, tableBox) {
                final maxTotal = _summary.officerWorkload
                    .map((r) => r.total)
                    .reduce((a, b) => a > b ? a : b);
                final isCompact = tableBox.maxWidth < 430;

                if (isCompact) {
                  return Column(
                    children: _summary.officerWorkload.map((row) {
                      final ratio = maxTotal == 0 ? 0.0 : row.total / maxTotal;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    row.officerLabel,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: theme.colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${row.total} assigned',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: statusColors.mutedText,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              children: [
                                _CompactWorkloadStat(
                                  label: 'In Prog',
                                  count: row.inProgress,
                                  color: statusColors.inProgress,
                                ),
                                _CompactWorkloadStat(
                                  label: 'Resolved',
                                  count: row.resolved,
                                  color: statusColors.solved,
                                ),
                                _CompactWorkloadStat(
                                  label: 'Unresolved',
                                  count: row.unresolved,
                                  color: statusColors.unresolved,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 5,
                                backgroundColor: statusColors.inputFill,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  theme.colorScheme.secondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  );
                }

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Officer',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: statusColors.mutedText,
                              ),
                            ),
                          ),
                          _WorkloadColHeader(
                            'Assigned',
                            statusColors.mutedText,
                          ),
                          _WorkloadColHeader(
                            'In Prog',
                            statusColors.inProgress,
                          ),
                          _WorkloadColHeader(
                            'Resolved',
                            statusColors.solved,
                          ),
                          _WorkloadColHeader(
                            'Unresolved',
                            statusColors.unresolved,
                            width: 74,
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: statusColors.cardBorder),
                    ..._summary.officerWorkload.map((row) {
                      final ratio = maxTotal == 0 ? 0.0 : row.total / maxTotal;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    row.officerLabel,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: theme.colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                                _WorkloadCountCell(
                                  '${row.total}',
                                  bold: true,
                                  color: theme.colorScheme.onSurface,
                                ),
                                _WorkloadCountCell(
                                  '${row.inProgress}',
                                  color: statusColors.inProgress,
                                ),
                                _WorkloadCountCell(
                                  '${row.resolved}',
                                  color: statusColors.solved,
                                ),
                                _WorkloadCountCell(
                                  '${row.unresolved}',
                                  color: statusColors.unresolved,
                                  width: 74,
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 5,
                                backgroundColor: statusColors.inputFill,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  theme.colorScheme.secondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                );
              },
            ),
    );

    final weekFmt = DateFormat('d MMM');
    final weekRangeLabel =
        '${weekFmt.format(_summary.weeklyWindowStart)} – ${weekFmt.format(_summary.weeklyWindowEnd)}';
    final maxSightings = _summary.weeklyHotspots.isEmpty
        ? 1
        : _summary.weeklyHotspots.first.sightingCount;

    final hotspotsCard = _AnalyticsSectionCard(
      title: 'Weekly Hotspot Zones',
      subtitle:
          'Areas with $kWeeklyHotspotMinSightings+ sightings within ${kWeeklyHotspotRadiusKm.toStringAsFixed(0)} km ($weekRangeLabel)',
      child: _summary.weeklyHotspots.isEmpty
          ? _AnalyticsEmptyNote(
              icon: Icons.location_off_outlined,
              text:
                  'No hotspot zones this week (requires $kWeeklyHotspotMinSightings+ sightings within ${kWeeklyHotspotRadiusKm.toStringAsFixed(0)} km).',
              color: statusColors.mutedText,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _summary.weeklyHotspots.map((zone) {
                final isHighActivity = zone.sightingCount >= 5;
                final badgeColor = isHighActivity
                    ? theme.colorScheme.primary
                    : statusColors.pending;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.local_fire_department_outlined,
                            size: 16,
                            color: badgeColor,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              zone.areaName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${zone.sightingCount} sightings',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: badgeColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (zone.sightingCount / maxSightings)
                              .clamp(0.0, 1.0),
                          minHeight: 6,
                          backgroundColor: statusColors.inputFill,
                          valueColor: AlwaysStoppedAnimation<Color>(badgeColor),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 840) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 6,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 220),
                  child: workloadCard,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 5,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 220),
                  child: hotspotsCard,
                ),
              ),
            ],
          );
        }
        return Column(
          children: [
            workloadCard,
            const SizedBox(height: 14),
            hotspotsCard,
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SmoothEntrance(
                delayMs: 0,
                child: _buildFilterPanel(theme, statusColors),
              ),
              const SizedBox(height: 14),
              SmoothEntrance(
                delayMs: 60,
                child: _buildKpiSection(theme, statusColors),
              ),
              const SizedBox(height: 14),
              SmoothEntrance(
                delayMs: 120,
                child: _buildChartsSection(theme, statusColors),
              ),
              const SizedBox(height: 14),
              SmoothEntrance(
                delayMs: 180,
                child: _buildToolsSection(theme, statusColors),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KpiCardData {
  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  const _KpiCardData({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.selected,
    required this.onTap,
  });
}

class _KpiMetricCard extends StatelessWidget {
  final _KpiCardData data;

  const _KpiMetricCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: data.selected ? data.accent : statusColors.cardBorder,
          width: data.selected ? 1.8 : 1,
        ),
      ),
      color: data.selected
          ? Color.alphaBlend(
              data.accent.withValues(alpha: isDark ? 0.14 : 0.06),
              theme.colorScheme.surface,
            )
          : theme.colorScheme.surface,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: data.onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      data.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: data.selected
                            ? data.accent
                            : statusColors.mutedText,
                      ),
                    ),
                  ),
                  Icon(data.icon, size: 18, color: data.accent),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                data.value,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                data.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: statusColors.mutedText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SecondaryMetricTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String detail;
  final Color accent;

  const _SecondaryMetricTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.detail,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 20, color: accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: statusColors.mutedText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: statusColors.mutedText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnalyticsSectionCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;

  const _AnalyticsSectionCard({
    required this.title,
    this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                style: TextStyle(
                  fontSize: 12,
                  color: statusColors.mutedText,
                ),
              ),
            ],
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

class _CompactWorkloadStat extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _CompactWorkloadStat({
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          '$label: $count',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _WorkloadColHeader extends StatelessWidget {
  final String text;
  final Color color;
  final double width;

  const _WorkloadColHeader(this.text, this.color, {this.width = 64});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Text(
        text,
        textAlign: TextAlign.end,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _WorkloadCountCell extends StatelessWidget {
  final String text;
  final Color color;
  final bool bold;
  final double width;

  const _WorkloadCountCell(
    this.text, {
    required this.color,
    this.bold = false,
    this.width = 64,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Text(
        text,
        textAlign: TextAlign.end,
        style: TextStyle(
          fontSize: 13,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _AnalyticsEmptyNote extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;

  const _AnalyticsEmptyNote({
    required this.icon,
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, color: color),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
