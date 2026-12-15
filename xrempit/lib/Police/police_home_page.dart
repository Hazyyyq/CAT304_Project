import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Components/status_pill.dart';
import '../Components/xrempit_logo.dart';
import '../Models/police_case_status.dart';
import '../Pages/comment_screen.dart';
import '../Pages/heatmap_screen.dart';
import '../Routes/app_routes.dart';
import '../Services/evidence_upload_service.dart';
import '../Services/fetch_report_service.dart';
import '../Services/firestore_service.dart';
import '../Services/police_action_service.dart';
import '../Theme/app_theme.dart';
import 'police_case_detail_screen.dart';
import 'police_triage_utils.dart';

class PoliceHomePage extends StatefulWidget {
  final Stream<List<ReportDetails>>? reportsStream;
  final PoliceActionService? actionService;
  final EvidenceUploadService? evidenceService;
  final Future<void> Function(GeoPoint point)? onOpenMap;
  final Widget? liveMapScreen;
  final DateTime? now;

  const PoliceHomePage({
    super.key,
    this.reportsStream,
    this.actionService,
    this.evidenceService,
    this.onOpenMap,
    this.liveMapScreen,
    this.now,
  });

  @override
  State<PoliceHomePage> createState() => _PoliceHomePageState();
}

class _PoliceHomePageState extends State<PoliceHomePage> {
  final TextEditingController _searchCtrl = TextEditingController();
  late Stream<List<ReportDetails>> _reportsStream;
  String _selectedFilter = 'All';
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _reportsStream = widget.reportsStream ?? _createLiveReportsStream();
  }

  @override
  void didUpdateWidget(covariant PoliceHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reportsStream != oldWidget.reportsStream) {
      _reportsStream = widget.reportsStream ?? _createLiveReportsStream();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Stream<List<ReportDetails>> _createLiveReportsStream() {
    return firestoreDb
        .collection('reports')
        .orderBy('Time', descending: true)
        .limit(200)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(ReportDetails.fromFirestore).toList(),
        );
  }

  Future<void> _handleOpenMap(GeoPoint point) async {
    if (widget.onOpenMap != null) {
      await widget.onOpenMap!(point);
      return;
    }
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

  Future<void> _handleSignOut() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    messenger.showSnackBar(
      const SnackBar(content: Text('Signed out successfully')),
    );
    navigator.pushNamedAndRemoveUntil(AppRoutes.auth, (route) => false);
  }

  String _mapVisibilityBadge(ReportDetails report) {
    if (parseCaseStatus(report.status).isResolved) return 'Resolved';
    final visible = isVisibleOnPublicMap(
      status: report.status,
      reportTime: report.timestamp,
      now: widget.now,
    );
    return visible ? 'Active on public map (<24h)' : 'Expired on map (>24h)';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Flexible(
              child: XRempitBrandMark(
                iconSize: 24,
                fontSize: 17,
                lightText: true,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: statusColors.inProgress,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'POLICE',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.map_outlined),
            tooltip: 'Live Map',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('Live Map')),
                    body: widget.liveMapScreen ?? const HeatmapScreen(),
                  ),
                ),
              );
            },
          ),
          const ThemeToggleButton(color: Color(0xFFF8FAFC)),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Sign Out',
            onPressed: _handleSignOut,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: StreamBuilder<List<ReportDetails>>(
            stream: _reportsStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Failed to load reports. Please check your connection.',
                      style: TextStyle(color: theme.colorScheme.error),
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final allReports = snapshot.data ?? const <ReportDetails>[];
              final visibleReports = filterAndSortPoliceReports(
                allReports,
                filter: _selectedFilter,
                query: _searchQuery,
              );

              return Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      border: Border(
                        bottom: BorderSide(color: statusColors.cardBorder),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: _searchCtrl,
                          onChanged: (value) {
                            setState(() => _searchQuery = value);
                          },
                          decoration: InputDecoration(
                            hintText: 'Search ID, location, details, or user...',
                            prefixIcon: const Icon(Icons.search, size: 20),
                            suffixIcon: _searchQuery.isEmpty
                                ? null
                                : IconButton(
                                    icon: const Icon(Icons.close, size: 18),
                                    tooltip: 'Clear search',
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  ),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: policeFilters.map((filter) {
                              final count = allReports
                                  .where((r) => matchesPoliceFilter(filter, r))
                                  .length;
                              final isSelected = _selectedFilter == filter;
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
                                    setState(() => _selectedFilter = filter);
                                  },
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: visibleReports.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.local_police_outlined,
                                    size: 46,
                                    color: statusColors.mutedText,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    _searchQuery.trim().isNotEmpty
                                        ? 'No reports match "${_searchQuery.trim()}"'
                                        : 'No $_selectedFilter reports found',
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
                            itemCount: visibleReports.length,
                            itemBuilder: (context, index) {
                              final report = visibleReports[index];
                              return _buildReportCard(
                                context,
                                report,
                                theme,
                                statusColors,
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

  Widget _buildReportCard(
    BuildContext context,
    ReportDetails report,
    ThemeData theme,
    XRempitStatusColors statusColors,
  ) {
    final displayId =
        report.reportId.trim().isEmpty ? report.docId : report.reportId;
    final displayType =
        report.type.trim().isEmpty ? 'Incident Report' : report.type;
    final displayUser =
        report.username.trim().isEmpty ? 'Unknown' : report.username;
    final formattedTime =
        DateFormat('dd MMM yyyy · HH:mm').format(report.timestamp);
    final validGeo = hasValidGeoPoint(report.geoPoint);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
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
                    displayId,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  displayType,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                StatusPill(status: report.status, type: report.type),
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
                  child: validGeo
                      ? GestureDetector(
                          onTap: () => _handleOpenMap(report.geoPoint!),
                          child: Text(
                            report.location.trim().isEmpty
                                ? '${report.geoPoint!.latitude.toStringAsFixed(5)}, ${report.geoPoint!.longitude.toStringAsFixed(5)} (Open Map)'
                                : '${report.location} (Open Map)',
                            style: TextStyle(
                              color: theme.colorScheme.secondary,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        )
                      : Text(
                          report.location.trim().isEmpty
                              ? 'No GPS pin'
                              : report.location,
                          style: TextStyle(color: statusColors.mutedText),
                        ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Reported by $displayUser · $formattedTime · ${_mapVisibilityBadge(report)}',
              style: TextStyle(
                fontSize: 12,
                color: statusColors.mutedText,
              ),
            ),
            if (report.lastActionSummary.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: statusColors.inputFill,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  report.lastActionSummary,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PoliceCaseDetailScreen(
                          report: report,
                          actionService: widget.actionService,
                          evidenceService: widget.evidenceService,
                          onOpenMap: widget.onOpenMap,
                          now: widget.now,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
                  label: const Text('Case Details'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CommentScreen(
                          reportId: displayId,
                          title: displayType,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.comment_outlined, size: 18),
                  label: const Text('Comments'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
