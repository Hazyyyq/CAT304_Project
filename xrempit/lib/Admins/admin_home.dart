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

class AdminHomePage extends StatefulWidget {
  const AdminHomePage({super.key});

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  static const List<String> _filters = ['All', 'SOS', 'Pending', 'Solved'];

  final reportsRef = firestoreDb.collection('reports');
  final commentsRef = firestoreDb.collection('comments_reports');
  String selectedFilter = 'All';

  Future<void> openMap(GeoPoint point) async {
    final url =
        'https://www.google.com/maps/search/?api=1&query=${point.latitude},${point.longitude}';
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open map.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error opening map: $e')),
      );
    }
  }

  Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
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

  Future<void> _updateReportStatus(String docId, String newStatus) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await reportsRef.doc(docId).update({'Status': newStatus});
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            newStatus == 'Solved'
                ? 'Marked as Resolved'
                : 'Marked as Unresolved',
          ),
        ),
      );
    } catch (e) {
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
          child: StreamBuilder<QuerySnapshot>(
            stream: reportsRef.orderBy('Time', descending: true).snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final List<QueryDocumentSnapshot> allReports =
                  List.of(snapshot.data!.docs);

              allReports.sort((a, b) {
                final dataA = a.data() as Map<String, dynamic>? ?? {};
                final dataB = b.data() as Map<String, dynamic>? ?? {};
                final rankA = reportPriorityRank(
                  dataA['Status']?.toString() ?? 'Pending',
                  dataA['Type']?.toString() ?? '',
                );
                final rankB = reportPriorityRank(
                  dataB['Status']?.toString() ?? 'Pending',
                  dataB['Type']?.toString() ?? '',
                );
                if (rankA != rankB) return rankA.compareTo(rankB);
                final timeA =
                    (dataA['Time'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
                final timeB =
                    (dataB['Time'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
                return timeB.compareTo(timeA);
              });

              final filteredReports = allReports.where((doc) {
                final data = doc.data() as Map<String, dynamic>? ?? {};
                return matchesReportFilter(
                  selectedFilter,
                  data['Status']?.toString() ?? 'Pending',
                  data['Type']?.toString() ?? '',
                );
              }).toList();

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
                        children: _filters.map((filter) {
                          final count = allReports.where((doc) {
                            final data =
                                doc.data() as Map<String, dynamic>? ?? {};
                            return matchesReportFilter(
                              filter,
                              data['Status']?.toString() ?? 'Pending',
                              data['Type']?.toString() ?? '',
                            );
                          }).length;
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
                              final data =
                                  report.data() as Map<String, dynamic>? ?? {};
                              final id = data['ID']?.toString() ?? report.id;
                              final geoPoint = data['GeoPoint'] as GeoPoint?;
                              final status =
                                  data['Status']?.toString() ?? 'Pending';
                              final type = data['Type']?.toString() ?? 'Report';
                              final details =
                                  data['Details']?.toString() ?? '';
                              final username =
                                  data['Username']?.toString() ?? 'Unknown';
                              final location =
                                  data['Location']?.toString() ?? '';
                              final rawTime = data['Time'] as Timestamp?;
                              final formattedTime = rawTime != null
                                  ? DateFormat('dd MMM yyyy · HH:mm')
                                      .format(rawTime.toDate())
                                  : 'Unknown time';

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
                                      Row(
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
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              type,
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w700,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          StatusPill(
                                            status: status,
                                            type: type,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        details.trim().isEmpty
                                            ? 'No description provided'
                                            : details,
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          color: details.trim().isEmpty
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
                                            child: geoPoint != null
                                                ? GestureDetector(
                                                    onTap: () =>
                                                        openMap(geoPoint),
                                                    child: Text(
                                                      location.trim().isEmpty
                                                          ? '${geoPoint.latitude.toStringAsFixed(5)}, ${geoPoint.longitude.toStringAsFixed(5)} (Open Map)'
                                                          : '$location (Open Map)',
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
                                                    location.trim().isEmpty
                                                        ? 'No location'
                                                        : location,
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
                                      const SizedBox(height: 14),
                                      Wrap(
                                        spacing: 10,
                                        runSpacing: 8,
                                        children: [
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
                                          if (status == 'Pending')
                                            ElevatedButton.icon(
                                              onPressed: () =>
                                                  _updateReportStatus(
                                                report.id,
                                                'Solved',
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
                                          if (status == 'Solved')
                                            OutlinedButton.icon(
                                              onPressed: () =>
                                                  _updateReportStatus(
                                                report.id,
                                                'Pending',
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
