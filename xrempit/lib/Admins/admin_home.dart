import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../Components/status_pill.dart';
import '../Components/xrempit_logo.dart';
import '../Services/fetch_report_service.dart';
import '../Services/firestore_service.dart';
import '../Theme/app_theme.dart';
import 'admin_archive_tab.dart';
import 'admin_case_detail.dart';
import 'admin_map_tab.dart';

class AdminHomePage extends StatefulWidget {
  const AdminHomePage({super.key});

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  static const List<String> _queueFilters = [
    'All Active',
    'All Active (<24h)',
    'Pending',
    'In Progress',
    'Unresolved',
    '>24h',
  ];

  final reportsRef = firestoreDb.collection('reports');
  final commentsRef = firestoreDb.collection('comments_reports');
  late final Stream<QuerySnapshot> _reportsStream;
  String _selectedQueueFilter = 'All Active';

  @override
  void initState() {
    super.initState();
    _reportsStream = reportsRef
        .orderBy('Time', descending: true)
        .limit(200)
        .snapshots();
  }

  Future<void> openMap(GeoPoint point) async {
    final url =
        'https://www.google.com/maps/search/?api=1&query=${point.latitude},${point.longitude}';
    final messenger = ScaffoldMessenger.of(context);
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else if (mounted) {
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

  void showComments(String reportId) {
    showDialog(
      context: context,
      builder: (context) {
        return StreamBuilder<DocumentSnapshot>(
          stream: commentsRef.doc(reportId).snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData || !snapshot.data!.exists) {
              return AlertDialog(
                title: Text('Comments ($reportId)'),
                content: const Text('No comments yet.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                ],
              );
            }

            final commentData = snapshot.data!.data() as Map<String, dynamic>?;
            final rawComments = commentData?['Comments'] as List<dynamic>? ?? [];
            final comments = rawComments
                .map((item) {
                  if (item is Map) {
                    return item['text']?.toString() ?? '';
                  }
                  return item?.toString() ?? '';
                })
                .where((text) => text.isNotEmpty)
                .toList();

            return AlertDialog(
              title: Text('Comments ($reportId)'),
              content: SizedBox(
                width: double.maxFinite,
                child: comments.isEmpty
                    ? const Text('No comments yet.')
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: comments.length,
                        separatorBuilder: (_, _) => const Divider(height: 12),
                        itemBuilder: (context, index) {
                          return Text('• ${comments[index]}');
                        },
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildLiveQueueTab(List<AdminReportItem> allReports) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    final activeReports = allReports.where((r) => !r.isSolved).toList();
    activeReports.sort((a, b) {
      final rankA = reportPriorityRank(a.status, a.type);
      final rankB = reportPriorityRank(b.status, b.type);
      if (rankA != rankB) return rankA.compareTo(rankB);
      return b.timestamp.compareTo(a.timestamp);
    });

    final filtered = activeReports.where((item) {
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
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  bottom: BorderSide(color: statusColors.cardBorder),
                ),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _queueFilters.map((filter) {
                    final count = activeReports
                        .where(
                          (item) => matchesAdminFilter(
                            filter,
                            item.status,
                            isOlderThan24h: item.isOlderThan24h(),
                          ),
                        )
                        .length;
                    final isSelected = _selectedQueueFilter == filter;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('$filter ($count)'),
                        selected: isSelected,
                        selectedColor:
                            theme.colorScheme.secondary.withValues(alpha: 0.16),
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? theme.colorScheme.secondary
                              : theme.colorScheme.onSurface,
                        ),
                        side: BorderSide(
                          color: isSelected
                              ? theme.colorScheme.secondary
                              : statusColors.cardBorder,
                        ),
                        onSelected: (_) {
                          setState(() => _selectedQueueFilter = filter);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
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
                            'No $_selectedQueueFilter reports',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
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

                        return Card(
                          margin: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 7,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: statusColors.inputFill,
                                              borderRadius:
                                                  BorderRadius.circular(6),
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
                                          if (expired24h)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: statusColors.mutedText
                                                    .withValues(alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(6),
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
                                    ),
                                    const SizedBox(width: 8),
                                    StatusPill(
                                      status: report.status,
                                      type: report.type,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  report.description.trim().isEmpty
                                      ? 'No description provided'
                                      : report.description,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    color: report.description.trim().isEmpty
                                        ? statusColors.mutedText
                                        : theme.colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.location_on_outlined,
                                      size: 16,
                                      color: statusColors.mutedText,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: report.geoPoint != null
                                          ? GestureDetector(
                                              onTap: () =>
                                                  openMap(report.geoPoint!),
                                              child: Text(
                                                report.location.trim().isEmpty
                                                    ? '${report.geoPoint!.latitude.toStringAsFixed(5)}, ${report.geoPoint!.longitude.toStringAsFixed(5)} (Open Map)'
                                                    : '${report.location} (Open Map)',
                                                style: TextStyle(
                                                  color: theme
                                                      .colorScheme.secondary,
                                                  fontWeight: FontWeight.w600,
                                                  decoration:
                                                      TextDecoration.underline,
                                                ),
                                              ),
                                            )
                                          : Text(
                                              report.location.trim().isEmpty
                                                  ? 'No location'
                                                  : report.location,
                                              style: TextStyle(
                                                color: statusColors.mutedText,
                                              ),
                                            ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Reported by ${report.username} · $formattedTime',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: statusColors.mutedText,
                                  ),
                                ),
                                const SizedBox(height: 14),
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
                                      onPressed: () =>
                                          showComments(report.reportId),
                                      icon: Icon(
                                        Icons.comment_outlined,
                                        size: 18,
                                        color: theme.colorScheme.secondary,
                                      ),
                                      label: const Text('Comments'),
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
    final statusColors = XRempitStatusColors.of(context);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Row(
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
                  color: statusColors.radarAccent,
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
          actions: [
            const ThemeToggleButton(color: Color(0xFFF8FAFC)),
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
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: statusColors.radarAccent,
            labelColor: const Color(0xFFF8FAFC),
            unselectedLabelColor: const Color(0xFF94A3B8),
            tabs: const [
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
            ],
          ),
        ),
        body: StreamBuilder<QuerySnapshot>(
          stream: _reportsStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text('Error: ${snapshot.error}'));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final allReports = snapshot.data!.docs
                .map(AdminReportItem.fromFirestore)
                .toList();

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
              ],
            );
          },
        ),
      ),
    );
  }
}
