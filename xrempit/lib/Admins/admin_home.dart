import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Components/report_image_preview.dart';
import '../Components/report_search_filter_bar.dart';
import '../Components/smooth_motion.dart';
import '../Components/status_pill.dart';
import '../Components/xrempit_logo.dart';
import '../Pages/user_profiles_screen.dart';
import '../Police/police_triage_utils.dart';
import '../Services/fetch_report_service.dart';
import '../Services/firestore_service.dart';
import '../Theme/app_theme.dart';
import 'admin_analytics_tab.dart';
import 'admin_archive_tab.dart';
import 'admin_case_detail.dart';
import 'admin_map_tab.dart';

class AdminHomePage extends StatefulWidget {
  final Stream<List<AdminReportItem>>? reportsStream;
  final Widget? profileScreen;

  const AdminHomePage({
    super.key,
    this.reportsStream,
    this.profileScreen,
  });

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  static const List<String> _queueFilters = [
    'Current Active',
    'Pending',
    'In Progress',
  ];

  late final Stream<List<AdminReportItem>> _reportsStream;
  final TextEditingController _queueSearchCtrl = TextEditingController();
  String _queueQuery = '';
  String _selectedQueueFilter = 'Current Active';

  @override
  void initState() {
    super.initState();
    _reportsStream = widget.reportsStream ??
        firestoreDb
            .collection('reports')
            .orderBy('Time', descending: true)
            .limit(80)
            .snapshots()
            .map(
              (snapshot) =>
                  snapshot.docs.map(AdminReportItem.fromFirestore).toList(),
            );
  }

  @override
  void dispose() {
    _queueSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> openMap(GeoPoint point) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final launched = await openGoogleMapsForPoint(point);
      if (!launched && mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not open map.')),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Error opening map: $e')),
        );
      }
    }
  }

  Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
  }

  void _openCaseDetail(AdminReportItem report) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CaseDetailScreen(
          reportDocId: report.docId,
          initialReport: report,
        ),
      ),
    );
  }

  Color? _queueFilterAccent(String filter, XRempitStatusColors statusColors) {
    switch (filter) {
      case 'Pending':
        return statusColors.pending;
      case 'In Progress':
        return statusColors.inProgress;
      default:
        return null;
    }
  }

  Widget _buildLiveQueueTab(List<AdminReportItem> allReports) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    final activeReports =
        allReports.where((r) => isPublicMapVisibleStatus(r.status)).toList();
    activeReports.sort((a, b) {
      final rankA = reportPriorityRank(a.status, a.type);
      final rankB = reportPriorityRank(b.status, b.type);
      if (rankA != rankB) return rankA.compareTo(rankB);
      return b.timestamp.compareTo(a.timestamp);
    });

    final filtered = activeReports.where((item) {
      if (!matchesArchiveSearch(item, _queueQuery)) return false;
      return matchesAdminFilter(
        _selectedQueueFilter,
        item.status,
        isOlderThan24h: item.isOlderThan24h(),
      );
    }).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: Column(
          children: [
            ReportSearchFilterBar(
              searchController: _queueSearchCtrl,
              searchQuery: _queueQuery,
              onSearchChanged: (value) {
                setState(() => _queueQuery = value);
              },
              onClearSearch: () {
                _queueSearchCtrl.clear();
                setState(() => _queueQuery = '');
              },
              primaryFilters: _queueFilters.map((filter) {
                final count = activeReports
                    .where(
                      (item) => matchesAdminFilter(
                        filter,
                        item.status,
                        isOlderThan24h: item.isOlderThan24h(),
                      ),
                    )
                    .length;
                return ReportFilterChipData(
                  label: '$filter ($count)',
                  selected: _selectedQueueFilter == filter,
                  accentColor: _queueFilterAccent(filter, statusColors),
                  onSelected: (_) {
                    setState(() => _selectedQueueFilter = filter);
                  },
                );
              }).toList(),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.inbox_outlined,
                              size: 46,
                              color: statusColors.mutedText,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _queueQuery.trim().isNotEmpty
                                  ? 'No reports match "${_queueQuery.trim()}"'
                                  : 'No $_selectedQueueFilter reports',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final report = filtered[index];
                        final formattedTime = DateFormat('dd MMM yyyy · HH:mm')
                            .format(report.timestamp);
                        final expired24h = report.isOlderThan24h();
                        final displayImageUrl = report.adminDisplayImageUrl;
                        final hasImage = displayImageUrl.trim().isNotEmpty;

                        final infoColumn = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: statusColors.inputFill,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    report.reportId,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  report.type,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                StatusPill(
                                  status: report.status,
                                  type: report.type,
                                ),
                                if (expired24h)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: statusColors.mutedText
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '>24h',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: statusColors.mutedText,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (report.description.trim().isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                report.description.trim(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  size: 16,
                                  color: statusColors.mutedText,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: hasValidGeoPoint(report.geoPoint)
                                      ? GestureDetector(
                                          onTap: () => openMap(report.geoPoint!),
                                          child: Text(
                                            report.location.trim().isEmpty
                                                ? '${report.geoPoint!.latitude.toStringAsFixed(5)}, ${report.geoPoint!.longitude.toStringAsFixed(5)} (Open Map)'
                                                : '${report.location} (Open Map)',
                                            style: TextStyle(
                                              color:
                                                  theme.colorScheme.secondary,
                                              fontWeight: FontWeight.w600,
                                              decoration:
                                                  TextDecoration.underline,
                                            ),
                                          ),
                                        )
                                      : Text(
                                          report.location.trim().isEmpty
                                              ? 'N/A'
                                              : report.location,
                                          style: TextStyle(
                                            color: statusColors.mutedText,
                                          ),
                                        ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 14,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'Reported by ${report.username}',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: statusColors.mutedText,
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.schedule_outlined,
                                      size: 13.5,
                                      color: statusColors.mutedText,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        formattedTime,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: statusColors.mutedText,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Icon(
                                  Icons.local_police_outlined,
                                  size: 15,
                                  color: report.assignedOfficer.isNotEmpty
                                      ? statusColors.inProgress
                                      : statusColors.mutedText,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    report.assignedOfficer.isNotEmpty
                                        ? 'Assigned: ${report.assignedOfficer}'
                                        : 'Unassigned',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: report.assignedOfficer.isNotEmpty
                                          ? statusColors.inProgress
                                          : statusColors.mutedText,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );

                        return ScrollRevealItem(
                          key: ValueKey('queue_${report.docId}'),
                          index: index,
                          child: Card(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 7,
                            ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (hasImage)
                                  LayoutBuilder(
                                    builder: (context, constraints) {
                                      final thumbSize =
                                          constraints.maxWidth < 320
                                              ? 84.0
                                              : 124.0;
                                      return Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(child: infoColumn),
                                          const SizedBox(width: 12),
                                          SizedBox(
                                            width: thumbSize,
                                            height: thumbSize,
                                            child: ReportImagePreview(
                                              url: displayImageUrl,
                                              height: thumbSize,
                                              fit: BoxFit.cover,
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  )
                                else
                                  infoColumn,
                                const SizedBox(height: 8),
                                const Divider(height: 1),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 8,
                                  children: [
                                    ElevatedButton.icon(
                                      onPressed: () => _openCaseDetail(report),
                                      icon: const Icon(
                                        Icons.visibility_outlined,
                                        size: 18,
                                      ),
                                      label: const Text('Inspect Case'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () => showAuditStatusDialog(
                                        context,
                                        report,
                                      ),
                                      icon: const Icon(
                                        Icons.verified_user_outlined,
                                        size: 18,
                                      ),
                                      label: const Text('Audit Status'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const XRempitBrandMark(
                  iconSize: 26,
                  fontSize: 18,
                  lightText: true,
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1D4ED8),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'HQ',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            const ThemeToggleButton(color: Color(0xFFF8FAFC)),
            IconButton(
              icon: const Icon(Icons.account_circle_outlined),
              tooltip: 'Profile',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        widget.profileScreen ?? const UserProfilesScreen(),
                  ),
                );
              },
            ),
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Sign Out',
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                await signOut();
                if (mounted) {
                  messenger.showSnackBar(
                    const SnackBar(content: Text('Signed out successfully')),
                  );
                }
              },
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.center,
            tabs: [
              Tab(
                icon: Icon(Icons.assignment_late_outlined, size: 18),
                text: 'Live Queue',
              ),
              Tab(
                icon: Icon(Icons.map_outlined, size: 18),
                text: 'HQ Map',
              ),
              Tab(
                icon: Icon(Icons.inventory_2_outlined, size: 18),
                text: 'Record Archive',
              ),
              Tab(
                icon: Icon(Icons.analytics_outlined, size: 18),
                text: 'Analytics',
              ),
            ],
          ),
        ),
        body: StreamBuilder<List<AdminReportItem>>(
          stream: _reportsStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text('Error: ${snapshot.error}'));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final allReports = snapshot.data ?? const <AdminReportItem>[];

            return TabBarView(
              children: [
                _buildLiveQueueTab(allReports),
                AdminMapTab(
                  reports: allReports,
                  onInspect: _openCaseDetail,
                  onOpenExternalMap: openMap,
                ),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: AdminArchiveTab(
                      reports: allReports,
                      onInspect: _openCaseDetail,
                    ),
                  ),
                ),
                AdminAnalyticsTab(
                  reports: allReports,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
