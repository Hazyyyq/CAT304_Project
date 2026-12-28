import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Components/report_block.dart';
import '../Components/smooth_motion.dart';
import '../Services/fetch_report_service.dart';
import '../Services/firestore_service.dart';
import '../Theme/app_theme.dart';

const List<String> liveReportFilters = [
  'All',
  'Pending',
  'In Progress',
  'Resolved',
  'Unresolved',
];

class ReportListScreen extends StatefulWidget {
  const ReportListScreen({super.key});

  @override
  State<ReportListScreen> createState() => _ReportListScreenState();
}

class _ReportListScreenState extends State<ReportListScreen> {
  final reportsRef = firestoreDb.collection('reports');
  late Stream<QuerySnapshot> _reportsStream;

  @override
  void initState() {
    super.initState();
    _reportsStream = _createRecentReportsStream();
  }

  Stream<QuerySnapshot> _createRecentReportsStream() {
    final cutoff = Timestamp.fromDate(
      DateTime.now().subtract(const Duration(hours: 24)),
    );
    return reportsRef
        .where('Time', isGreaterThanOrEqualTo: cutoff)
        .orderBy('Time', descending: true)
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Reports'),
        actions: const [
          ThemeToggleButton(color: Color(0xFFF8FAFC)),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: StreamBuilder<QuerySnapshot>(
            stream: _reportsStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text('Error loading reports: ${snapshot.error}'),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final reports = (snapshot.data?.docs ?? [])
                  .map(AdminReportItem.fromFirestore)
                  .toList();

              return LiveReportsView(
                reports: reports,
                onRefresh: () async {
                  setState(() {
                    _reportsStream = _createRecentReportsStream();
                  });
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class LiveReportsView extends StatefulWidget {
  final List<AdminReportItem> reports;
  final Future<void> Function()? onRefresh;
  final DateTime? nowOverride;

  const LiveReportsView({
    super.key,
    required this.reports,
    this.onRefresh,
    this.nowOverride,
  });

  @override
  State<LiveReportsView> createState() => _LiveReportsViewState();
}

class _LiveReportsViewState extends State<LiveReportsView> {
  String _selectedFilter = 'All';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final now = widget.nowOverride ?? DateTime.now();

    final recentReports = widget.reports
        .where((item) => !item.isOlderThan24h(now: now))
        .toList();

    recentReports.sort((a, b) {
      final rankA = reportPriorityRank(a.status, a.type);
      final rankB = reportPriorityRank(b.status, b.type);
      if (rankA != rankB) return rankA.compareTo(rankB);
      return b.timestamp.compareTo(a.timestamp);
    });

    final filteredReports = recentReports
        .where(
          (item) => matchesReportFilter(_selectedFilter, item.status, item.type),
        )
        .toList();

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(
              bottom: BorderSide(color: statusColors.cardBorder),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: liveReportFilters.map((filter) {
                    final count = recentReports
                        .where(
                          (item) => matchesReportFilter(
                            filter,
                            item.status,
                            item.type,
                          ),
                        )
                        .length;
                    final isSelected = _selectedFilter == filter;
                    final chipAccent = filter == 'All'
                        ? theme.colorScheme.secondary
                        : statusColors.colorForStatus(filter);
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('$filter ($count)'),
                        selected: isSelected,
                        showCheckmark: false,
                        backgroundColor: statusColors.inputFill,
                        selectedColor: chipAccent.withValues(
                          alpha:
                              theme.brightness == Brightness.dark ? 0.22 : 0.14,
                        ),
                        labelStyle: TextStyle(
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                          color: isSelected
                              ? chipAccent
                              : theme.colorScheme.onSurface,
                        ),
                        side: BorderSide(
                          color: isSelected
                              ? chipAccent
                              : statusColors.cardBorder,
                        ),
                        onSelected: (_) {
                          setState(() => _selectedFilter = filter);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.schedule,
                    size: 14,
                    color: statusColors.mutedText,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Showing cases within the last 24h only',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: statusColors.mutedText,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: filteredReports.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 48,
                          color: statusColors.mutedText,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _selectedFilter == 'All'
                              ? 'No recent reports'
                              : 'No $_selectedFilter reports',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _selectedFilter == 'All'
                              ? 'Cases reported within the last 24 hours will appear here.'
                              : 'No $_selectedFilter cases found within the last 24 hours.',
                          style: TextStyle(color: statusColors.mutedText),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: widget.onRefresh ?? () async {},
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    itemCount: filteredReports.length,
                    itemBuilder: (context, index) {
                      final report = filteredReports[index];
                      return ScrollRevealItem(
                        key: ValueKey('live_${report.docId}'),
                        index: index,
                        child: ReportBlock(
                          reportId: report.reportId,
                          title: report.type,
                          description: report.description,
                          date: DateFormat('yyyy-MM-dd').format(report.timestamp),
                          time: DateFormat('HH:mm:ss').format(report.timestamp),
                          status: report.status,
                          location: report.location,
                          type: report.type,
                          imageUrl: report.imageURL,
                          geoPoint: report.geoPoint,
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
