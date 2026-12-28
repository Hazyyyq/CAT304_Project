import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Components/report_image_preview.dart';
import '../Components/smooth_motion.dart';
import '../Components/status_pill.dart';
import '../Models/police_action_report.dart';
import '../Models/police_case_status.dart';
import '../Pages/comment_screen.dart';
import '../Services/evidence_upload_service.dart';
import '../Services/fetch_report_service.dart';
import '../Services/firestore_service.dart';
import '../Services/police_action_service.dart';
import '../Theme/app_theme.dart';
import 'police_action_form_screen.dart';
import 'police_triage_utils.dart';

class PoliceCaseDetailScreen extends StatefulWidget {
  final ReportDetails report;
  final Stream<ReportDetails>? reportStream;
  final PoliceActionService? actionService;
  final EvidenceUploadService? evidenceService;
  final Future<void> Function(GeoPoint point)? onOpenMap;
  final VoidCallback? onTakeAction;
  final DateTime? now;
  final Stream<String?>? prioritizedReportStream;
  final String? initialPrioritizedDocId;
  final Future<void> Function(String? reportDocId)? onSetPrioritizedReport;

  const PoliceCaseDetailScreen({
    super.key,
    required this.report,
    this.reportStream,
    this.actionService,
    this.evidenceService,
    this.onOpenMap,
    this.onTakeAction,
    this.now,
    this.prioritizedReportStream,
    this.initialPrioritizedDocId,
    this.onSetPrioritizedReport,
  });

  @override
  State<PoliceCaseDetailScreen> createState() => _PoliceCaseDetailScreenState();
}

class _PoliceCaseDetailScreenState extends State<PoliceCaseDetailScreen> {
  late Stream<ReportDetails> _reportStream;
  late Stream<List<PoliceActionReport>> _actionsStream;
  Stream<String?>? _prioritizedStream;
  bool _updatingPriority = false;

  @override
  void initState() {
    super.initState();
    _reportStream = _createReportStream();
    _actionsStream = _createActionsStream();
    _prioritizedStream = widget.prioritizedReportStream;
  }

  @override
  void didUpdateWidget(covariant PoliceCaseDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.report.docId != oldWidget.report.docId ||
        widget.reportStream != oldWidget.reportStream) {
      _reportStream = _createReportStream();
    }
    if (widget.report.docId != oldWidget.report.docId ||
        widget.actionService != oldWidget.actionService) {
      _actionsStream = _createActionsStream();
    }
    if (widget.prioritizedReportStream != oldWidget.prioritizedReportStream) {
      _prioritizedStream = widget.prioritizedReportStream;
    }
  }

  Stream<ReportDetails> _createReportStream() {
    if (widget.reportStream != null) {
      return widget.reportStream!;
    }
    if (widget.actionService != null || Firebase.apps.isEmpty) {
      return Stream<ReportDetails>.value(widget.report);
    }
    return firestoreDb
        .collection('reports')
        .doc(widget.report.docId)
        .snapshots()
        .where((doc) => doc.exists)
        .map(ReportDetails.fromFirestore);
  }

  Future<void> _togglePrioritized(bool currentlyPrioritized) async {
    final handler = widget.onSetPrioritizedReport;
    if (handler == null || _updatingPriority) return;
    setState(() => _updatingPriority = true);
    try {
      await handler(currentlyPrioritized ? null : widget.report.docId);
    } finally {
      if (mounted) {
        setState(() => _updatingPriority = false);
      }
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
    final allHttpUrls =
        refs.isNotEmpty && refs.every(ReportImagePreview.isValidHttpUrl);
    if (allHttpUrls) {
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Evidence Attachments'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: refs.map((url) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ReportImagePreview(
                      url: url,
                      height: 180,
                      borderRadius: 8,
                      fit: BoxFit.cover,
                    ),
                  );
                }).toList(),
              ),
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
      return;
    }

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

  String _publicVisibilityLabel(ReportDetails report) {
    if (parseCaseStatus(report.status).isResolved) {
      return 'Cleared from public map (Resolved)';
    }
    final visible = isVisibleOnPublicMap(
      status: report.status,
      reportTime: report.timestamp,
      now: widget.now,
    );
    return visible
        ? 'Visible on public map'
        : 'Hidden from public map (>24H)';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return StreamBuilder<ReportDetails>(
      stream: _reportStream,
      initialData: widget.report,
      builder: (context, reportSnapshot) {
        final report = reportSnapshot.data ?? widget.report;
        final displayId =
            report.reportId.trim().isEmpty ? report.docId : report.reportId;
        final displayType =
            report.type.trim().isEmpty ? 'Incident Report' : report.type;
        final displayUser = report.username.trim().isEmpty
            ? 'Unknown reporter'
            : report.username;
        final formattedTime =
            DateFormat('dd MMM yyyy · HH:mm').format(report.timestamp);
        final validGeo = hasValidGeoPoint(report.geoPoint);
        final effectiveStatus = report.status;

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
              child: StreamBuilder<String?>(
                stream: _prioritizedStream,
                initialData: widget.initialPrioritizedDocId,
                builder: (context, prioritySnapshot) {
                  final rawPrioritizedId = prioritySnapshot.data;
                  final allowPrioritize =
                      widget.onSetPrioritizedReport != null &&
                          canPrioritizeStatus(effectiveStatus);
                  final isPrioritized = allowPrioritize &&
                      rawPrioritizedId?.trim() == report.docId;

                  return StreamBuilder<List<PoliceActionReport>>(
                    stream: _actionsStream,
                    builder: (context, snapshot) {
                      return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  SmoothEntrance(
                    durationMs: 360,
                    slideOffsetY: 0.03,
                    beginScale: 0.985,
                    child: Card(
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
                          Builder(
                            builder: (context) {
                              final visibleOnMap =
                                  !parseCaseStatus(report.status).isResolved &&
                                      isVisibleOnPublicMap(
                                        status: report.status,
                                        reportTime: report.timestamp,
                                        now: widget.now,
                                      );
                              final badgeColor = visibleOnMap
                                  ? statusColors.solved
                                  : statusColors.mutedText;
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: badgeColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      visibleOnMap
                                          ? Icons.public
                                          : Icons.visibility_off_outlined,
                                      size: 16,
                                      color: badgeColor,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        _publicVisibilityLabel(report),
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: badgeColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 12),
                          Text(
                            report.description.trim().isEmpty
                                ? 'N/A'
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
                                      ? 'N/A'
                                      : report.location,
                                  style: TextStyle(
                                    color: report.location.trim().isEmpty
                                        ? statusColors.mutedText
                                        : null,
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
                                'Reported by $displayUser',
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
                                        imageUrl: report.imageURL,
                                        status: effectiveStatus,
                                        location: report.location,
                                        description: report.description,
                                        reportedAt: formattedTime,
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.comment_outlined,
                                    size: 18),
                                label: const Text('Comments'),
                              ),
                              ElevatedButton.icon(
                                onPressed: widget.onTakeAction ??
                                    () {
                                      Navigator.push<bool>(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              PoliceActionFormScreen(
                                            report: report,
                                            actionService: widget.actionService,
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
                              if (allowPrioritize)
                                OutlinedButton.icon(
                                  onPressed: _updatingPriority
                                      ? null
                                      : () => _togglePrioritized(isPrioritized),
                                  style: isPrioritized
                                      ? OutlinedButton.styleFrom(
                                          foregroundColor:
                                              theme.colorScheme.primary,
                                          side: BorderSide(
                                            color: theme.colorScheme.primary,
                                          ),
                                          backgroundColor: theme
                                              .colorScheme.primary
                                              .withValues(alpha: 0.08),
                                        )
                                      : null,
                                  icon: Icon(
                                    isPrioritized
                                        ? Icons.push_pin
                                        : Icons.push_pin_outlined,
                                    size: 18,
                                  ),
                                  label: Text(
                                    isPrioritized
                                        ? 'Prioritized'
                                        : 'Prioritize',
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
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
                  );
                },
              ),
            ),
          ),
        );
      },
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
            style: TextStyle(color: Theme.of(context).colorScheme.error),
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
