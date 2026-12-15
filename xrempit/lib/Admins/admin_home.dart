import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Components/status_pill.dart';
import '../Components/xrempit_logo.dart';
import '../Models/police_case_status.dart';
import '../Police/police_case_detail_screen.dart';
import '../Police/police_triage_utils.dart';
import '../Services/evidence_upload_service.dart';
import '../Services/fetch_report_service.dart';
import '../Services/firestore_service.dart';
import '../Services/police_action_service.dart';
import '../Theme/app_theme.dart';

class AdminHomePage extends StatefulWidget {
  static const List<String> adminFilters = [
    'All',
    'SOS',
    'Pending',
    'In Progress',
    'Unresolved',
    'Resolved',
  ];

  final Stream<List<ReportDetails>>? reportsStream;
  final PoliceActionService? actionService;
  final EvidenceUploadService? evidenceService;
  final Future<void> Function(String docId, String newStatus)? onUpdateStatus;

  const AdminHomePage({
    super.key,
    this.reportsStream,
    this.actionService,
    this.evidenceService,
    this.onUpdateStatus,
  });

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  late Stream<List<ReportDetails>> _reportsStream;
  String selectedFilter = 'All';

  @override
  void initState() {
    super.initState();
    _reportsStream = widget.reportsStream ?? _createLiveReportsStream();
  }

  @override
  void didUpdateWidget(covariant AdminHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reportsStream != oldWidget.reportsStream) {
      _reportsStream = widget.reportsStream ?? _createLiveReportsStream();
    }
  }

  Stream<List<ReportDetails>> _createLiveReportsStream() {
    return firestoreDb
        .collection('reports')
        .orderBy('Time', descending: true)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(ReportDetails.fromFirestore).toList(),
        );
  }

  Future<void> openMap(GeoPoint point) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final launched = await openGoogleMapsForPoint(point);
      if (!launched) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not open map.')),
        );
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Error opening map: $e')),
      );
    }
  }

  Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
  }

  void showComments(String reportId) {
    final commentsRef = firestoreDb.collection('comments_reports');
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

  Future<void> _updateReportStatus(String docId, String newStatus) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (widget.onUpdateStatus != null) {
        await widget.onUpdateStatus!(docId, newStatus);
      } else {
        await firestoreDb.collection('reports').doc(docId).update({
          'Status': newStatus,
          'isResolved': parseCaseStatus(newStatus).isResolved,
        });
      }
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            parseCaseStatus(newStatus).isResolved
                ? 'Marked as Resolved'
                : 'Marked as Unresolved',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Flexible(
              child: XRempitBrandMark(
                iconSize: 26,
                fontSize: 18,
                lightText: true,
              ),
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
              messenger.showSnackBar(
                const SnackBar(content: Text('Signed out successfully')),
              );
            },
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: StreamBuilder<List<ReportDetails>>(
            stream: _reportsStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    'Failed to load reports.',
                    style: TextStyle(color: statusColors.sos),
                  ),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final allReports = List<ReportDetails>.of(
                snapshot.data ?? const <ReportDetails>[],
              );

              allReports.sort((a, b) {
                final rankA = policePriorityRank(a.status, a.type);
                final rankB = policePriorityRank(b.status, b.type);
                if (rankA != rankB) return rankA.compareTo(rankB);
                return b.timestamp.compareTo(a.timestamp);
              });

              final filteredReports = allReports
                  .where(
                    (report) => matchesReportFilter(
                      selectedFilter,
                      report.status,
                      report.type,
                    ),
                  )
                  .toList();

              return Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      border: Border(
                        bottom: BorderSide(color: statusColors.cardBorder),
                      ),
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: AdminHomePage.adminFilters.map((filter) {
                          final count = allReports
                              .where(
                                (r) => matchesReportFilter(
                                  filter,
                                  r.status,
                                  r.type,
                                ),
                              )
                              .length;
                          final isSelected = selectedFilter == filter;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text('$filter ($count)'),
                              selected: isSelected,
                              selectedColor: theme.colorScheme.secondary
                                  .withValues(alpha: 0.16),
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
                                setState(() => selectedFilter = filter);
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  Expanded(
                    child: filteredReports.isEmpty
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
                                  'No $selectedFilter reports found',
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
                            itemCount: filteredReports.length,
                            itemBuilder: (context, index) {
                              final report = filteredReports[index];
                              final id = report.reportId.trim().isEmpty
                                  ? report.docId
                                  : report.reportId;
                              final geoPoint = report.geoPoint;
                              final validGeo = hasValidGeoPoint(geoPoint);
                              final isResolved =
                                  parseCaseStatus(report.status).isResolved;
                              final type = report.type.trim().isEmpty
                                  ? 'Report'
                                  : report.type;
                              final username = report.username.trim().isEmpty
                                  ? 'Unknown'
                                  : report.username;
                              final formattedTime =
                                  DateFormat('dd MMM yyyy · HH:mm')
                                      .format(report.timestamp);

                              return Card(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 7,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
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
                                              id,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          Text(
                                            type,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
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
                                          color:
                                              report.description.trim().isEmpty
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
                                            child: validGeo
                                                ? GestureDetector(
                                                    onTap: () =>
                                                        openMap(geoPoint!),
                                                    child: Text(
                                                      report.location
                                                              .trim()
                                                              .isEmpty
                                                          ? '${geoPoint!.latitude.toStringAsFixed(5)}, ${geoPoint.longitude.toStringAsFixed(5)} (Open Map)'
                                                          : '${report.location} (Open Map)',
                                                      style: TextStyle(
                                                        color: theme.colorScheme
                                                            .secondary,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        decoration:
                                                            TextDecoration
                                                                .underline,
                                                      ),
                                                    ),
                                                  )
                                                : Text(
                                                    report.location
                                                            .trim()
                                                            .isEmpty
                                                        ? 'No location'
                                                        : report.location,
                                                    style: TextStyle(
                                                      color: statusColors
                                                          .mutedText,
                                                    ),
                                                  ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Reported by $username · $formattedTime',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: statusColors.mutedText,
                                        ),
                                      ),
                                      if (report.lastActionSummary
                                          .trim()
                                          .isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: statusColors.inputFill,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            'Latest Police Action: ${report.lastActionSummary.trim()}',
                                            style:
                                                const TextStyle(fontSize: 13),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 14),
                                      Wrap(
                                        spacing: 10,
                                        runSpacing: 8,
                                        children: [
                                          OutlinedButton.icon(
                                            onPressed: () {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      PoliceCaseDetailScreen(
                                                    report: report,
                                                    actionService:
                                                        widget.actionService,
                                                    evidenceService:
                                                        widget.evidenceService,
                                                    allowRecordAction: false,
                                                  ),
                                                ),
                                              );
                                            },
                                            icon: Icon(
                                              Icons.local_police_outlined,
                                              size: 18,
                                              color: statusColors.inProgress,
                                            ),
                                            label: const Text('Police Actions'),
                                          ),
                                          OutlinedButton.icon(
                                            onPressed: () => showComments(id),
                                            icon: Icon(
                                              Icons.comment_outlined,
                                              size: 18,
                                              color:
                                                  theme.colorScheme.secondary,
                                            ),
                                            label: const Text('View Comments'),
                                          ),
                                          if (!isResolved)
                                            ElevatedButton.icon(
                                              onPressed: () =>
                                                  _updateReportStatus(
                                                report.docId,
                                                'Resolved',
                                              ),
                                              icon: const Icon(
                                                Icons.check_circle_outline,
                                                size: 18,
                                              ),
                                              label: const Text(
                                                'Mark as Resolved',
                                              ),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor:
                                                    statusColors.solved,
                                                foregroundColor: Colors.white,
                                              ),
                                            ),
                                          if (isResolved)
                                            OutlinedButton.icon(
                                              onPressed: () =>
                                                  _updateReportStatus(
                                                report.docId,
                                                'Unresolved',
                                              ),
                                              icon: Icon(
                                                Icons.undo,
                                                size: 18,
                                                color: statusColors.sos,
                                              ),
                                              label: Text(
                                                'Mark as Unresolved',
                                                style: TextStyle(
                                                  color: statusColors.sos,
                                                ),
                                              ),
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
              );
            },
          ),
        ),
      ),
    );
  }
}
