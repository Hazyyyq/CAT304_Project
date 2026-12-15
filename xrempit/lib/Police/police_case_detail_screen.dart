import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Components/status_pill.dart';
import '../Models/police_action_report.dart';
import '../Models/police_case_status.dart';
import '../Pages/comment_screen.dart';
import '../Services/evidence_upload_service.dart';
import '../Services/fetch_report_service.dart';
import '../Services/police_action_service.dart';
import '../Theme/app_theme.dart';
import 'police_action_form_screen.dart';
import 'police_triage_utils.dart';

class PoliceCaseDetailScreen extends StatefulWidget {
  final ReportDetails report;
  final PoliceActionService? actionService;
  final EvidenceUploadService? evidenceService;
  final Future<void> Function(GeoPoint point)? onOpenMap;
  final VoidCallback? onTakeAction;
  final bool allowRecordAction;
  final DateTime? now;

  const PoliceCaseDetailScreen({
    super.key,
    required this.report,
    this.actionService,
    this.evidenceService,
    this.onOpenMap,
    this.onTakeAction,
    this.allowRecordAction = true,
    this.now,
  });

  @override
  State<PoliceCaseDetailScreen> createState() => _PoliceCaseDetailScreenState();
}

class _PoliceCaseDetailScreenState extends State<PoliceCaseDetailScreen> {
  late Stream<List<PoliceActionReport>> _actionsStream;

  @override
  void initState() {
    super.initState();
    _actionsStream = _createActionsStream();
  }

  @override
  void didUpdateWidget(covariant PoliceCaseDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.report.docId != oldWidget.report.docId ||
        widget.actionService != oldWidget.actionService) {
      _actionsStream = _createActionsStream();
    }
  }

  Stream<List<PoliceActionReport>> _createActionsStream() {
    final service = widget.actionService ?? PoliceActionService();
    return service.watchCaseActions(widget.report.docId);
  }

  Future<void> _handleOpenMap(BuildContext context, GeoPoint point) async {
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

  void _showEvidenceDialog(BuildContext context, List<String> refs) {
    final service = widget.evidenceService ?? EvidenceUploadService();
    final future = Future.wait<Uint8List?>(
      refs.map((ref) => service.loadBytes(ref).catchError((_) => null)),
    );

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Evidence Attachments'),
        content: SizedBox(
          width: double.maxFinite,
          child: FutureBuilder<List<Uint8List?>>(
            future: future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox(
                  height: 120,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final items = snapshot.data ?? const <Uint8List?>[];
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(items.length, (index) {
                    final bytes = items[index];
                    if (bytes == null || bytes.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('Evidence unavailable'),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(
                          bytes,
                          height: 180,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Padding(
                            padding: EdgeInsets.all(12),
                            child: Text('Evidence preview unavailable'),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  String _publicVisibilityLabel(String status) {
    if (parseCaseStatus(status).isResolved) {
      return 'Cleared from public map (Resolved)';
    }
    final visible = isVisibleOnPublicMap(
      status: status,
      reportTime: widget.report.timestamp,
      now: widget.now,
    );
    return visible
        ? 'Visible on public map (<24h active)'
        : 'Hidden from public map (>24h archived)';
  }

  ReportDetails _reportWithStatus(String status) {
    final r = widget.report;
    return ReportDetails(
      docId: r.docId,
      reportId: r.reportId,
      description: r.description,
      location: r.location,
      status: status,
      type: r.type,
      timestamp: r.timestamp,
      geoPoint: r.geoPoint,
      userId: r.userId,
      username: r.username,
      lastActionSummary: r.lastActionSummary,
      lastActionBy: r.lastActionBy,
      lastActionBadge: r.lastActionBadge,
      lastActionAt: r.lastActionAt,
    );
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final displayId =
        report.reportId.trim().isEmpty ? report.docId : report.reportId;
    final displayType =
        report.type.trim().isEmpty ? 'Incident Report' : report.type;
    final displayUser =
        report.username.trim().isEmpty ? 'Unknown reporter' : report.username;
    final formattedTime =
        DateFormat('dd MMM yyyy · HH:mm').format(report.timestamp);
    final validGeo = hasValidGeoPoint(report.geoPoint);

    return Scaffold(
      appBar: AppBar(
        title: Text('Case $displayId'),
        actions: const [
          ThemeToggleButton(color: Color(0xFFF8FAFC)),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: StreamBuilder<List<PoliceActionReport>>(
            stream: _actionsStream,
            builder: (context, snapshot) {
              final actions = snapshot.data ?? const <PoliceActionReport>[];
              final baselineTime = report.lastActionAt ?? report.timestamp;
              final hasNewerAction = actions.isNotEmpty &&
                  actions.first.actionTakenAt.isAfter(baselineTime);
              final effectiveStatus = hasNewerAction
                  ? actions.first.status.firestoreValue
                  : report.status;

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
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
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              StatusPill(
                                status: effectiveStatus,
                                type: report.type,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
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
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.location_on_outlined,
                                size: 17,
                                color: statusColors.mutedText,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  report.location.trim().isEmpty
                                      ? (validGeo
                                          ? '${report.geoPoint!.latitude.toStringAsFixed(5)}, ${report.geoPoint!.longitude.toStringAsFixed(5)}'
                                          : 'No location recorded')
                                      : report.location,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Reported by $displayUser · $formattedTime',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: statusColors.mutedText,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _publicVisibilityLabel(effectiveStatus),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: statusColors.radarAccent,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              if (validGeo)
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      _handleOpenMap(context, report.geoPoint!),
                                  icon:
                                      const Icon(Icons.map_outlined, size: 18),
                                  label: const Text('Open in Maps'),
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
                                icon: const Icon(Icons.comment_outlined,
                                    size: 18),
                                label: const Text('Comments'),
                              ),
                              if (widget.allowRecordAction)
                                ElevatedButton.icon(
                                  onPressed: widget.onTakeAction ??
                                      () {
                                        Navigator.push<bool>(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                PoliceActionFormScreen(
                                              report: _reportWithStatus(
                                                  effectiveStatus),
                                              actionService:
                                                  widget.actionService,
                                              evidenceService:
                                                  widget.evidenceService,
                                            ),
                                          ),
                                        );
                                      },
                                  icon: const Icon(
                                      Icons.assignment_turned_in_outlined,
                                      size: 18),
                                  label: const Text('Record Police Action'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Police Action Timeline',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  _buildTimelineSection(context, snapshot, statusColors),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTimelineSection(
    BuildContext context,
    AsyncSnapshot<List<PoliceActionReport>> snapshot,
    XRempitStatusColors statusColors,
  ) {
    if (snapshot.hasError) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Failed to load police actions.',
            style: TextStyle(color: statusColors.sos),
          ),
        ),
      );
    }
    if (snapshot.connectionState == ConnectionState.waiting &&
        !snapshot.hasData) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final actions = snapshot.data ?? const <PoliceActionReport>[];
    if (actions.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'No police actions logged yet.',
            style: TextStyle(color: statusColors.mutedText),
          ),
        ),
      );
    }
    return Column(
      children: actions.map((action) {
        final actionTime =
            DateFormat('dd MMM yyyy · HH:mm').format(action.actionTakenAt);
        final officerLabel = action.officerBadge.isEmpty
            ? action.officerName
            : '${action.officerName} (${action.officerBadge})';
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StatusPill(
                      status: action.status.firestoreValue,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        actionTime,
                        style: TextStyle(
                          fontSize: 12,
                          color: statusColors.mutedText,
                        ),
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(action.actionSummary),
                if (action.roadblockLocation.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Roadblock / Ops Location: ${action.roadblockLocation}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: statusColors.mutedText,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  'Officer: ${officerLabel.trim().isEmpty ? 'Unknown officer' : officerLabel}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: statusColors.mutedText,
                  ),
                ),
                if (action.evidenceRefs.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        Icons.photo_library_outlined,
                        size: 16,
                        color: statusColors.radarAccent,
                      ),
                      Text(
                        '${action.evidenceRefs.length} evidence attachment(s)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: statusColors.radarAccent,
                        ),
                      ),
                      TextButton(
                        onPressed: () => _showEvidenceDialog(
                          context,
                          action.evidenceRefs,
                        ),
                        child: const Text('View Evidence'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
