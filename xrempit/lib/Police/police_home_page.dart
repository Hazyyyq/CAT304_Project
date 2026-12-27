import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Components/report_image_preview.dart';
import '../Components/report_search_filter_bar.dart';
import '../Components/status_pill.dart';
import '../Components/xrempit_logo.dart';
import '../Models/police_case_status.dart';
import '../Pages/comment_screen.dart';
import '../Pages/heatmap_screen.dart';
import '../Pages/user_profiles_screen.dart';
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
  final Stream<String?>? prioritizedReportStream;
  final Future<void> Function(String? reportDocId)? onSetPrioritizedReport;
  final String? currentOfficerUid;
  final PoliceActionService? actionService;
  final EvidenceUploadService? evidenceService;
  final Future<void> Function(GeoPoint point)? onOpenMap;
  final Widget? liveMapScreen;
  final Widget? profileScreen;
  final DateTime? now;

  const PoliceHomePage({
    super.key,
    this.reportsStream,
    this.prioritizedReportStream,
    this.onSetPrioritizedReport,
    this.currentOfficerUid,
    this.actionService,
    this.evidenceService,
    this.onOpenMap,
    this.liveMapScreen,
    this.profileScreen,
    this.now,
  });

  @override
  State<PoliceHomePage> createState() => _PoliceHomePageState();
}

class _PoliceHomePageState extends State<PoliceHomePage> {
  final TextEditingController _searchCtrl = TextEditingController();
  late Stream<List<ReportDetails>> _reportsStream;
  late Stream<String?> _prioritizedStream;
  String _officerUid = '';
  String _selectedFilter = 'All';
  String _searchQuery = '';
  bool _updatingPriority = false;

  String _resolveOfficerUid() {
    if (widget.currentOfficerUid != null) {
      return widget.currentOfficerUid!.trim();
    }
    if (widget.reportsStream != null && widget.prioritizedReportStream == null) {
      return '';
    }
    try {
      return FirebaseAuth.instance.currentUser?.uid.trim() ?? '';
    } catch (_) {
      return '';
    }
  }

  Stream<String?> _toBroadcastPriorityStream(Stream<String?> stream) {
    return stream.isBroadcast ? stream : stream.asBroadcastStream();
  }

  @override
  void initState() {
    super.initState();
    _officerUid = _resolveOfficerUid();
    _reportsStream = widget.reportsStream ?? _createLiveReportsStream();
    _prioritizedStream = _toBroadcastPriorityStream(
      widget.prioritizedReportStream ?? _createPrioritizedStream(),
    );
  }

  @override
  void didUpdateWidget(covariant PoliceHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextUid = _resolveOfficerUid();
    if (widget.reportsStream != oldWidget.reportsStream ||
        nextUid != _officerUid) {
      _officerUid = nextUid;
      _reportsStream = widget.reportsStream ?? _createLiveReportsStream();
    }
    if (widget.prioritizedReportStream != oldWidget.prioritizedReportStream ||
        nextUid != _officerUid) {
      _prioritizedStream = _toBroadcastPriorityStream(
        widget.prioritizedReportStream ?? _createPrioritizedStream(),
      );
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Stream<List<ReportDetails>> _createLiveReportsStream() {
    if (_officerUid.isEmpty) {
      return Stream.value(const <ReportDetails>[]);
    }
    return firestoreDb
        .collection('reports')
        .where('assignedOfficerUid', isEqualTo: _officerUid)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(ReportDetails.fromFirestore).toList(),
        );
  }

  Stream<String?> _createPrioritizedStream() {
    if (_officerUid.isEmpty) {
      return Stream<String?>.value(null).asBroadcastStream();
    }
    return watchOfficerPrioritizedReportId(_officerUid).asBroadcastStream();
  }

  Future<void> _setPrioritized(String? nextDocId) async {
    if (_updatingPriority) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _updatingPriority = true);
    try {
      if (widget.onSetPrioritizedReport != null) {
        await widget.onSetPrioritizedReport!(nextDocId);
      } else {
        await setOfficerPrioritizedReport(
          officerUid: _officerUid,
          reportDocId: nextDocId,
        );
      }
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to update priority: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _updatingPriority = false);
      }
    }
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
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const XRempitBrandMark(
                iconSize: 24,
                fontSize: 17,
                lightText: true,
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
                    body: widget.liveMapScreen ??
                        const HeatmapScreen(isPoliceView: true),
                  ),
                ),
              );
            },
          ),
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
            onPressed: _handleSignOut,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: StreamBuilder<String?>(
            stream: _prioritizedStream,
            builder: (context, prioritySnapshot) {
              final rawPrioritizedDocId = prioritySnapshot.data;
              return StreamBuilder<List<ReportDetails>>(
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
                  final effectivePrioritizedDocId =
                      resolveEffectivePrioritizedDocId(
                    allReports,
                    rawPrioritizedDocId,
                  );
                  ReportDetails? prioritizedReport;
                  if (effectivePrioritizedDocId != null) {
                    for (final item in allReports) {
                      if (item.docId == effectivePrioritizedDocId) {
                        prioritizedReport = item;
                        break;
                      }
                    }
                  }
                  final visibleReports = filterAndSortPoliceReports(
                    allReports,
                    filter: _selectedFilter,
                    query: _searchQuery,
                    prioritizedDocId: effectivePrioritizedDocId,
                  );

                  return Column(
                    children: [
                      ReportSearchFilterBar(
                        searchController: _searchCtrl,
                        searchQuery: _searchQuery,
                        onSearchChanged: (value) {
                          setState(() => _searchQuery = value);
                        },
                        onClearSearch: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                        primaryFilters: policeFilters.map((filter) {
                          final count = allReports
                              .where((r) => matchesPoliceFilter(filter, r))
                              .length;
                          return ReportFilterChipData(
                            label: '$filter ($count)',
                            selected: _selectedFilter == filter,
                            onSelected: (_) {
                              setState(() => _selectedFilter = filter);
                            },
                          );
                        }).toList(),
                      ),
                      if (prioritizedReport != null)
                        Container(
                          margin: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: theme.colorScheme.primary
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.push_pin,
                                size: 16,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Prioritized: ${prioritizedReport.reportId.trim().isEmpty ? prioritizedReport.docId : prioritizedReport.reportId} · Live Map filtered to this case',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: _updatingPriority
                                    ? null
                                    : () => _setPrioritized(null),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text('Clear'),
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
                                            : (allReports.isEmpty
                                                ? 'No cases assigned to you yet'
                                                : 'No $_selectedFilter reports found'),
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
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                itemCount: visibleReports.length,
                                itemBuilder: (context, index) {
                                  final report = visibleReports[index];
                                  return _buildReportCard(
                                    context,
                                    report,
                                    theme,
                                    statusColors,
                                    isPrioritized:
                                        effectivePrioritizedDocId ==
                                            report.docId,
                                  );
                                },
                              ),
                      ),
                    ],
                  );
                },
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
    XRempitStatusColors statusColors, {
    bool isPrioritized = false,
  }) {
    final displayId =
        report.reportId.trim().isEmpty ? report.docId : report.reportId;
    final displayType =
        report.type.trim().isEmpty ? 'Incident Report' : report.type;
    final displayUser =
        report.username.trim().isEmpty ? 'Unknown' : report.username;
    final formattedTime =
        DateFormat('dd MMM yyyy · HH:mm').format(report.timestamp);
    final validGeo = hasValidGeoPoint(report.geoPoint);
    final hasImage = report.imageURL.trim().isNotEmpty;
    final allowPrioritize = canPrioritizeStatus(report.status);

    final leftColumn = Column(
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
            if (isPrioritized)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.push_pin,
                      size: 12,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'PRIORITIZED',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.primary,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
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
      ],
    );

    final actionButtons = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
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
                    prioritizedReportStream: _prioritizedStream,
                    initialPrioritizedDocId:
                        isPrioritized ? report.docId : null,
                    onSetPrioritizedReport: _setPrioritized,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.fact_check_outlined, size: 18),
            label: const Text('Case Details'),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CommentScreen(
                    reportId: displayId,
                    title: displayType,
                    imageUrl: report.imageURL,
                    status: report.status,
                    location: report.location,
                    description: report.description,
                    reportedAt: formattedTime,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.comment_outlined, size: 18),
            label: const Text('Comments'),
          ),
          if (allowPrioritize) ...[
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: _updatingPriority
                  ? null
                  : () => _setPrioritized(isPrioritized ? null : report.docId),
              style: isPrioritized
                  ? OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.primary,
                      side: BorderSide(color: theme.colorScheme.primary),
                      backgroundColor:
                          theme.colorScheme.primary.withValues(alpha: 0.08),
                    )
                  : null,
              icon: Icon(
                isPrioritized ? Icons.push_pin : Icons.push_pin_outlined,
                size: 18,
              ),
              label: Text(isPrioritized ? 'Prioritized' : 'Prioritize'),
            ),
          ],
        ],
      ),
    );

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      shape: isPrioritized
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: theme.colorScheme.primary, width: 1.5),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hasImage)
              LayoutBuilder(
                builder: (context, constraints) {
                  final thumbSize = constraints.maxWidth < 320 ? 84.0 : 124.0;
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: leftColumn),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: thumbSize,
                        height: thumbSize,
                        child: ReportImagePreview(
                          url: report.imageURL,
                          height: thumbSize,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ],
                  );
                },
              )
            else
              leftColumn,
            const SizedBox(height: 12),
            actionButtons,
          ],
        ),
      ),
    );
  }
}
