import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../Components/comment_message_tile.dart';
import '../Components/report_image_preview.dart';
import '../Components/smooth_motion.dart';
import '../Components/status_pill.dart';
import '../Models/police_action_report.dart';
import '../Models/police_case_status.dart';
import '../Police/police_triage_utils.dart';
import '../Services/admin_audit_service.dart';
import '../Services/ai_detection_service.dart';
import '../Services/comment_service.dart';
import '../Services/evidence_upload_service.dart';
import '../Services/fetch_report_service.dart';
import '../Services/firestore_service.dart';
import '../Services/media_upload_service.dart';
import '../Services/police_action_service.dart';
import '../Services/report_media_service.dart';
import '../Theme/app_theme.dart';
import 'assign_officer_dialog.dart';

class CaseDetailScreen extends StatefulWidget {
  final String reportDocId;
  final AdminReportItem? initialReport;

  const CaseDetailScreen({
    super.key,
    required this.reportDocId,
    this.initialReport,
  });

  @override
  State<CaseDetailScreen> createState() => _CaseDetailScreenState();
}

class _CaseDetailScreenState extends State<CaseDetailScreen> {
  final MediaUploadService _mediaService = MediaUploadService();
  final AiDetectionService _aiService = AiDetectionService();
  late final Stream<DocumentSnapshot> _reportStream;
  late final Stream<List<PoliceActionReport>> _policeActionsStream;
  late final Stream<QuerySnapshot> _auditStream;
  String? _cachedCommentsReportId;
  Stream<DocumentSnapshot>? _commentsStream;
  bool _isSavingAudit = false;
  bool _isAnalyzingPhoto = false;
  bool _isAssigningOfficer = false;

  Stream<DocumentSnapshot>? _getCommentsStream(String reportId) {
    final cleanId = reportId.trim();
    if (cleanId.isEmpty) return null;
    if (_cachedCommentsReportId != cleanId || _commentsStream == null) {
      _cachedCommentsReportId = cleanId;
      _commentsStream =
          firestoreDb.collection('comments_reports').doc(cleanId).snapshots();
    }
    return _commentsStream;
  }

  @override
  void initState() {
    super.initState();
    _reportStream = firestoreDb
        .collection('reports')
        .doc(widget.reportDocId)
        .snapshots();
    _policeActionsStream =
        PoliceActionService().watchCaseActions(widget.reportDocId);
    _auditStream = firestoreDb
        .collection('reports')
        .doc(widget.reportDocId)
        .collection('audit_logs')
        .orderBy('timestamp', descending: true)
        .snapshots();
  }

  Future<void> _uploadAndAnalyzePhoto(AdminReportItem report) async {
    if (_isAnalyzingPhoto) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final ({XFile file, Uint8List bytes})? picked;
    try {
      picked = await _mediaService.pickImage(
        ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 70,
      );
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Could not open gallery: $e')),
      );
      return;
    }
    if (picked == null || !mounted) return;

    setState(() => _isAnalyzingPhoto = true);
    try {
      final result = await _aiService.analyzeImageBytes(picked.bytes);
      final originalIfMissing = report.imageURL.trim().isEmpty
          ? AiDetectionService.encodeBytesAsDataUrl(picked.bytes)
          : '';
      await _aiService.saveReportAiAnalysis(
        docId: report.docId,
        reportId: report.reportId,
        scannedImageURL: result.annotatedImageDataUrl,
        aiViolations: result.violations,
        originalImageURLIfMissing: originalIfMissing,
      );
      if (!mounted) return;
      final tagText = result.violations.isEmpty
          ? 'No violations detected.'
          : 'Tags: ${result.violations.join(', ')}';
      final engine =
          result.provider == 'gemini' ? 'Gemini AI (fallback)' : 'YOLO';
      messenger?.showSnackBar(
        SnackBar(content: Text('$engine scan complete. $tagText')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            'AI scan failed: $e',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isAnalyzingPhoto = false);
      }
    }
  }

  Future<void> _rescanExistingPhoto(AdminReportItem report) async {
    if (_isAnalyzingPhoto) return;
    final rawRef = report.imageURL.trim().isNotEmpty
        ? report.imageURL.trim()
        : report.scannedImageURL.trim();
    if (rawRef.isEmpty) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _isAnalyzingPhoto = true);
    try {
      final AiAnalysisResult result;
      if (ReportImagePreview.isValidHttpUrl(rawRef)) {
        final storageBytes =
            await ReportMediaService().loadStorageUrlBytes(rawRef);
        if (storageBytes != null && storageBytes.isNotEmpty) {
          result = await _aiService.analyzeImageBytes(storageBytes);
        } else {
          result = await _aiService.analyzeImageUrl(rawRef);
        }
      } else {
        result = await _aiService.analyzeImageUrl(rawRef);
      }
      await _aiService.saveReportAiAnalysis(
        docId: report.docId,
        reportId: report.reportId,
        scannedImageURL: result.annotatedImageDataUrl,
        aiViolations: result.violations,
      );
      if (!mounted) return;
      final tagText = result.violations.isEmpty
          ? 'No violations detected.'
          : 'Tags: ${result.violations.join(', ')}';
      final engine =
          result.provider == 'gemini' ? 'Gemini AI (fallback)' : 'YOLO';
      messenger?.showSnackBar(
        SnackBar(content: Text('$engine re-scan complete. $tagText')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            'AI re-scan failed: $e',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isAnalyzingPhoto = false);
      }
    }
  }

  Future<void> _openMap(GeoPoint point) async {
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

  Future<void> _handleAssignOfficer(AdminReportItem report) async {
    final selected = await showAssignOfficerDialog(
      context,
      reportId: report.reportId,
      currentOfficerUid: report.assignedOfficerUid,
      currentOfficerLabel: report.assignedOfficer,
    );
    if (selected == null || !mounted) return;
    if (selected.uid == report.assignedOfficerUid) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isAssigningOfficer = true);
    try {
      await assignReportToOfficer(
        docId: report.docId,
        currentStatus: report.status,
        officer: selected,
        previousOfficerLabel: report.assignedOfficer,
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Assigned case to ${selected.displayLabel}.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to assign officer: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isAssigningOfficer = false);
      }
    }
  }

  Future<bool> _handleAuditSave(
    AdminReportItem report,
    String toStatus,
    String note,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isSavingAudit = true);
    try {
      await auditReportStatusUpdate(
        docId: report.docId,
        fromStatus: report.status,
        toStatus: toStatus,
        note: note,
      );
      if (!mounted) return true;
      messenger.showSnackBar(
        SnackBar(content: Text('Status updated to $toStatus and logged.')),
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      final isPermissionError = e.toString().contains('permission-denied');
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            isPermissionError
                ? 'Permission denied: publish the audit_logs rule in Firebase Console.'
                : 'Failed to update status: $e',
          ),
        ),
      );
      return false;
    } finally {
      if (mounted) {
        setState(() => _isSavingAudit = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initialReport != null
              ? 'Case ${widget.initialReport!.reportId}'
              : 'Case Details',
        ),
        actions: const [
          ThemeToggleButton(color: Color(0xFFF8FAFC)),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: _reportStream,
        builder: (context, snapshot) {
          AdminReportItem? report = widget.initialReport;
          if (snapshot.hasData && snapshot.data!.exists) {
            report = AdminReportItem.fromFirestore(snapshot.data!);
          }

          if (report == null) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            return const Center(child: Text('Report record not found.'));
          }

          final currentReport = report;
          final expired24h = currentReport.isOlderThan24h();
          final visibleOnPublicMap =
              isPublicMapVisibleStatus(currentReport.status) && !expired24h;
          final formattedTime = DateFormat('dd MMM yyyy · HH:mm:ss')
              .format(currentReport.timestamp);

          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SectionCard(
                      title: 'Case & Reporter Details',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: statusColors.inputFill,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  currentReport.reportId,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                currentReport.type,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              StatusPill(
                                status: currentReport.status,
                                type: currentReport.type,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: (visibleOnPublicMap
                                      ? statusColors.solved
                                      : statusColors.mutedText)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  visibleOnPublicMap
                                      ? Icons.public
                                      : Icons.visibility_off_outlined,
                                  size: 16,
                                  color: visibleOnPublicMap
                                      ? statusColors.solved
                                      : statusColors.mutedText,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    visibleOnPublicMap
                                        ? 'Active on public map'
                                        : expired24h
                                            ? 'Hidden from public map (>24H)'
                                            : 'Hidden from public map (status: ${currentReport.status})',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: visibleOnPublicMap
                                          ? statusColors.solved
                                          : statusColors.mutedText,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          _MetaRow(
                            label: 'Description',
                            value: currentReport.description.trim().isEmpty
                                ? 'N/A'
                                : currentReport.description,
                          ),
                          _MetaRow(
                            label: 'Reporter',
                            value: currentReport.username,
                          ),
                          _MetaRow(
                            label: 'Submitted',
                            value: formattedTime,
                          ),
                          _MetaRow(
                            label: 'Location',
                            value: currentReport.location.trim().isEmpty
                                ? 'N/A'
                                : currentReport.location,
                          ),
                          _MetaRow(
                            label: 'Assigned Officer',
                            value: currentReport.assignedOfficer.isEmpty
                                ? 'Unassigned'
                                : currentReport.assignedOfficer,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              ElevatedButton.icon(
                                onPressed: _isAssigningOfficer
                                    ? null
                                    : () => _handleAssignOfficer(currentReport),
                                icon: Icon(
                                  currentReport.assignedOfficer.isEmpty
                                      ? Icons.person_add_alt_1_outlined
                                      : Icons.swap_horiz,
                                  size: 18,
                                ),
                                label: Text(
                                  _isAssigningOfficer
                                      ? 'Assigning...'
                                      : (currentReport.assignedOfficer.isEmpty
                                          ? 'Assign Officer'
                                          : 'Reassign Officer'),
                                ),
                              ),
                              if (hasValidGeoPoint(currentReport.geoPoint))
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      _openMap(currentReport.geoPoint!),
                                  icon: Icon(
                                    Icons.map_outlined,
                                    color: theme.colorScheme.secondary,
                                  ),
                                  label: Text(
                                    'Open Google Maps (${currentReport.geoPoint!.latitude.toStringAsFixed(5)}, ${currentReport.geoPoint!.longitude.toStringAsFixed(5)})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    _SectionCard(
                      title: 'Incident Photo & AI Violation Tags',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (currentReport.adminDisplayImageUrl.isNotEmpty) ...[
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: (currentReport.hasScannedImage
                                        ? statusColors.inProgress
                                        : statusColors.mutedText)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    currentReport.hasScannedImage
                                        ? Icons.document_scanner_outlined
                                        : Icons.image_outlined,
                                    size: 14,
                                    color: currentReport.hasScannedImage
                                        ? statusColors.inProgress
                                        : statusColors.mutedText,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    currentReport.hasScannedImage
                                        ? 'AI Scanned Photo'
                                        : 'Original Photo (AI server offline / unscanned)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: currentReport.hasScannedImage
                                          ? statusColors.inProgress
                                          : statusColors.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ReportImagePreview(
                              url: currentReport.adminDisplayImageUrl,
                              height: 420,
                            ),
                          ] else
                            _EmptyNoteRow(
                              icon: Icons.image_not_supported_outlined,
                              text: 'No incident photo uploaded yet.',
                              color: statusColors.mutedText,
                            ),
                          const SizedBox(height: 12),
                          if (currentReport.aiViolations.isNotEmpty)
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: currentReport.aiViolations
                                  .map(
                                    (tag) => Chip(
                                      label: Text(
                                        tag,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: theme.colorScheme.error,
                                        ),
                                      ),
                                      avatar: Icon(
                                        Icons.warning_amber_rounded,
                                        size: 16,
                                        color: theme.colorScheme.error,
                                      ),
                                      side: BorderSide(
                                        color: theme.colorScheme.error
                                            .withValues(alpha: 0.45),
                                      ),
                                      backgroundColor: theme.colorScheme.error
                                          .withValues(alpha: 0.08),
                                    ),
                                  )
                                  .toList(),
                            )
                          else
                            _EmptyNoteRow(
                              icon: Icons.document_scanner_outlined,
                              text: 'No AI violation tags recorded.',
                              color: statusColors.mutedText,
                            ),
                          if (_isAnalyzingPhoto) ...[
                            const SizedBox(height: 12),
                            const LinearProgressIndicator(),
                            const SizedBox(height: 6),
                            Text(
                              'Running AI violation scan...',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: statusColors.mutedText,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ElevatedButton.icon(
                                onPressed: _isAnalyzingPhoto
                                    ? null
                                    : () =>
                                        _uploadAndAnalyzePhoto(currentReport),
                                icon: const Icon(
                                  Icons.document_scanner_outlined,
                                  size: 18,
                                ),
                                label: const Text('Upload & AI Scan'),
                              ),
                              if (currentReport.adminDisplayImageUrl.isNotEmpty)
                                OutlinedButton.icon(
                                  onPressed: _isAnalyzingPhoto
                                      ? null
                                      : () =>
                                          _rescanExistingPhoto(currentReport),
                                  icon: const Icon(Icons.refresh, size: 18),
                                  label: const Text('Re-run AI Scan'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    _SectionCard(
                      title: 'Officer Action & Evidence',
                      child: StreamBuilder<List<PoliceActionReport>>(
                        stream: _policeActionsStream,
                        builder: (context, actionSnapshot) {
                          final policeActions =
                              actionSnapshot.data ?? const <PoliceActionReport>[];
                          final hasSummaryMetadata =
                              currentReport.assignedOfficer.isNotEmpty ||
                                  currentReport.officerNote.isNotEmpty ||
                                  currentReport.evidenceURL.isNotEmpty;

                          if (!hasSummaryMetadata && policeActions.isEmpty) {
                            return _EmptyNoteRow(
                              icon: Icons.local_police_outlined,
                              text: 'No officer field report submitted yet.',
                              color: statusColors.mutedText,
                            );
                          }

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (currentReport.assignedOfficer.isNotEmpty)
                                _MetaRow(
                                  label: 'Officer',
                                  value: currentReport.assignedOfficer,
                                ),
                              if (currentReport.officerNote.isNotEmpty)
                                _MetaRow(
                                  label: 'Action Note',
                                  value: currentReport.officerNote,
                                ),
                              if (currentReport.evidenceURL.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                ReportImagePreview(
                                  url: currentReport.evidenceURL,
                                  height: 320,
                                ),
                              ],
                              if (policeActions.isNotEmpty) ...[
                                if (hasSummaryMetadata) ...[
                                  const SizedBox(height: 12),
                                  const Divider(height: 1),
                                  const SizedBox(height: 12),
                                ],
                                ...policeActions.map((action) {
                                  final actionTime =
                                      DateFormat('dd MMM yyyy · HH:mm')
                                          .format(action.actionTakenAt);
                                  final badgeText =
                                      action.officerBadge.trim().isNotEmpty
                                          ? ' (${action.officerBadge.trim()})'
                                          : '';
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: statusColors.inputFill,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${action.officerName}$badgeText',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            StatusPill(
                                              status: action.status.firestoreValue,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          actionTime,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: statusColors.mutedText,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(action.actionSummary),
                                        if (action.roadblockLocation
                                            .trim()
                                            .isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            'Roadblock: ${action.roadblockLocation}',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: statusColors.mutedText,
                                            ),
                                          ),
                                        ],
                                        if (action.evidenceRefs.isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          _AdminPoliceEvidenceGallery(
                                            evidenceRefs: action.evidenceRefs,
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                }),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    AdminAuditControlsCard(
                      currentStatus: currentReport.status,
                      isSaving: _isSavingAudit,
                      onSave: (status, note) =>
                          _handleAuditSave(currentReport, status, note),
                    ),
                    const SizedBox(height: 14),
                    _SectionCard(
                      title: 'Status Audit Timeline',
                      child: StreamBuilder<QuerySnapshot>(
                        stream: _auditStream,
                        builder: (context, auditSnapshot) {
                          if (auditSnapshot.hasError) {
                            final isPermissionError = auditSnapshot.error
                                .toString()
                                .contains('permission-denied');
                            return _EmptyNoteRow(
                              icon: Icons.lock_outline,
                              text: isPermissionError
                                  ? 'Audit history requires the audit_logs Firestore rule in Firebase Console.'
                                  : 'Error loading audit logs: ${auditSnapshot.error}',
                              color: statusColors.mutedText,
                            );
                          }
                          if (auditSnapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }

                          final logs = auditSnapshot.data?.docs ?? [];
                          if (logs.isEmpty) {
                            return _EmptyNoteRow(
                              icon: Icons.history,
                              text: 'No status audit changes recorded yet.',
                              color: statusColors.mutedText,
                            );
                          }

                          return Column(
                            children: logs.map((doc) {
                              final data =
                                  doc.data() as Map<String, dynamic>? ?? {};
                              final fromStatus =
                                  data['fromStatus']?.toString() ?? 'Unknown';
                              final toStatus =
                                  data['toStatus']?.toString() ?? 'Unknown';
                              final actor =
                                  data['changedByName']?.toString() ?? 'Admin';
                              final note = data['note']?.toString() ?? '';
                              final rawTs = data['timestamp'];
                              final tsText = rawTs is Timestamp
                                  ? DateFormat('dd MMM yyyy · HH:mm')
                                      .format(rawTs.toDate())
                                  : 'Pending timestamp';

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.swap_horiz,
                                      size: 18,
                                      color: theme.colorScheme.secondary,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '$fromStatus → $toStatus',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            '$actor · $tsText',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: statusColors.mutedText,
                                            ),
                                          ),
                                          if (note.trim().isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              note,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    _SectionCard(
                      title: 'Public Comments (${currentReport.reportId})',
                      child: Builder(
                        builder: (context) {
                          final commentsStream =
                              _getCommentsStream(currentReport.reportId);
                          if (commentsStream == null) {
                            return _EmptyNoteRow(
                              icon: Icons.forum_outlined,
                              text: 'No comments yet.',
                              color: statusColors.mutedText,
                            );
                          }
                          return StreamBuilder<DocumentSnapshot>(
                            stream: commentsStream,
                            builder: (context, commentSnapshot) {
                              if (commentSnapshot.hasError) {
                                return _EmptyNoteRow(
                                  icon: Icons.error_outline,
                                  text: 'Unable to load comments.',
                                  color: theme.colorScheme.error,
                                );
                              }
                              if (!commentSnapshot.hasData ||
                                  !commentSnapshot.data!.exists) {
                                return _EmptyNoteRow(
                                  icon: Icons.forum_outlined,
                                  text: 'No comments yet.',
                                  color: statusColors.mutedText,
                                );
                              }

                              final commentData = commentSnapshot.data!.data()
                                  as Map<String, dynamic>?;
                              final rawComments =
                                  commentData?['Comments'] as List<dynamic>? ??
                                      [];
                              final comments = parseCommentEntries(rawComments);

                              if (comments.isEmpty) {
                                return _EmptyNoteRow(
                                  icon: Icons.forum_outlined,
                                  text: 'No comments yet.',
                                  color: statusColors.mutedText,
                                );
                              }

                              String? currentUid;
                              try {
                                currentUid =
                                    FirebaseAuth.instance.currentUser?.uid;
                              } catch (_) {
                                currentUid = null;
                              }

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children:
                                    List.generate(comments.length, (index) {
                                  final entry = comments[index];
                                  return CommentMessageTile(
                                    entry: entry,
                                    isMine:
                                        isCurrentUserComment(entry, currentUid),
                                    showProfile: shouldShowCommentProfile(
                                      comments,
                                      index,
                                    ),
                                  );
                                }),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class AdminAuditControlsCard extends StatefulWidget {
  final String currentStatus;
  final bool isSaving;
  final Future<bool> Function(String selectedStatus, String note) onSave;

  const AdminAuditControlsCard({
    super.key,
    required this.currentStatus,
    required this.isSaving,
    required this.onSave,
  });

  @override
  State<AdminAuditControlsCard> createState() => _AdminAuditControlsCardState();
}

class _AdminAuditControlsCardState extends State<AdminAuditControlsCard> {
  late String _selectedStatus;
  final TextEditingController _noteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedStatus = normalizeAuditStatus(widget.currentStatus);
  }

  @override
  void didUpdateWidget(covariant AdminAuditControlsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentStatus != widget.currentStatus) {
      _selectedStatus = normalizeAuditStatus(widget.currentStatus);
    }
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);

    return _SectionCard(
      title: 'Admin Status Audit',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: adminAuditStatuses.map((status) {
              final selected = _selectedStatus == status;
              final isDark = Theme.of(context).brightness == Brightness.dark;
              final badgeColor = statusColors.colorForStatus(status);
              return ChoiceChip(
                label: Text(status),
                selected: selected,
                backgroundColor: statusColors.inputFill,
                selectedColor:
                    badgeColor.withValues(alpha: isDark ? 0.22 : 0.14),
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? badgeColor
                      : Theme.of(context).colorScheme.onSurface,
                ),
                side: BorderSide(
                  color: selected ? badgeColor : statusColors.cardBorder,
                ),
                onSelected: widget.isSaving
                    ? null
                    : (isSelected) {
                        if (isSelected) {
                          setState(() => _selectedStatus = status);
                        }
                      },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _noteCtrl,
            enabled: !widget.isSaving,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: 'Add audit note or remarks (Optional)',
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: widget.isSaving
                  ? null
                  : () async {
                      final note = _noteCtrl.text.trim();
                      final saved = await widget.onSave(_selectedStatus, note);
                      if (saved && mounted) {
                        _noteCtrl.clear();
                      }
                    },
              icon: widget.isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.verified_user_outlined, size: 18),
              label: const Text('Save Status & Log Audit'),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showAuditStatusDialog(
  BuildContext context,
  AdminReportItem report,
) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  return showDialog<void>(
    context: context,
    builder: (_) => _AuditStatusDialog(
      report: report,
      messenger: messenger,
    ),
  );
}

class _AuditStatusDialog extends StatefulWidget {
  final AdminReportItem report;
  final ScaffoldMessengerState? messenger;

  const _AuditStatusDialog({
    required this.report,
    required this.messenger,
  });

  @override
  State<_AuditStatusDialog> createState() => _AuditStatusDialogState();
}

class _AuditStatusDialogState extends State<_AuditStatusDialog> {
  late String _selectedStatus;
  late String _assignedUid;
  late String _assignedLabel;
  late final TextEditingController _noteCtrl;
  bool _saving = false;
  bool _assigning = false;

  @override
  void initState() {
    super.initState();
    _selectedStatus = normalizeAuditStatus(widget.report.status);
    _assignedUid = widget.report.assignedOfficerUid;
    _assignedLabel = widget.report.assignedOfficer;
    _noteCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);
    final busy = _saving || _assigning;

    return AlertDialog(
      title: Text('Audit Status (${widget.report.reportId})'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: adminAuditStatuses.map((status) {
                final isSelected = _selectedStatus == status;
                final isDark = Theme.of(context).brightness == Brightness.dark;
                final color = statusColors.colorForStatus(status);
                return ChoiceChip(
                  label: Text(status),
                  selected: isSelected,
                  backgroundColor: statusColors.inputFill,
                  selectedColor: color.withValues(alpha: isDark ? 0.22 : 0.14),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? color
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                  side: BorderSide(
                    color: isSelected ? color : statusColors.cardBorder,
                  ),
                  onSelected: busy
                      ? null
                      : (_) => setState(() => _selectedStatus = status),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: statusColors.inputFill,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.local_police_outlined,
                    size: 16,
                    color: _assignedLabel.isNotEmpty
                        ? statusColors.inProgress
                        : statusColors.mutedText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Assigned Officer',
                          style: TextStyle(
                            fontSize: 11,
                            color: statusColors.mutedText,
                          ),
                        ),
                        Text(
                          _assignedLabel.isEmpty
                              ? 'Unassigned'
                              : _assignedLabel,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () async {
                            final picked = await showAssignOfficerDialog(
                              context,
                              reportId: widget.report.reportId,
                              currentOfficerUid: _assignedUid,
                              currentOfficerLabel: _assignedLabel,
                            );
                            if (picked == null || !mounted) return;
                            if (picked.uid == _assignedUid) return;
                            setState(() => _assigning = true);
                            try {
                              await assignReportToOfficer(
                                docId: widget.report.docId,
                                currentStatus: _selectedStatus,
                                officer: picked,
                                previousOfficerLabel: _assignedLabel,
                              );
                              if (!mounted) return;
                              setState(() {
                                _assignedUid = picked.uid;
                                _assignedLabel = picked.displayLabel;
                                _assigning = false;
                              });
                              widget.messenger?.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Assigned to ${picked.displayLabel}.',
                                  ),
                                ),
                              );
                            } catch (e) {
                              if (mounted) {
                                setState(() => _assigning = false);
                              }
                              widget.messenger?.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Failed to assign officer: $e',
                                  ),
                                ),
                              );
                            }
                          },
                    child: Text(
                      _assigning
                          ? 'Saving...'
                          : (_assignedLabel.isEmpty
                              ? 'Assign Officer'
                              : 'Change'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              enabled: !busy,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'Audit note (Optional)',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: busy
              ? null
              : () async {
                  final navigator = Navigator.of(context);
                  setState(() => _saving = true);
                  try {
                    await auditReportStatusUpdate(
                      docId: widget.report.docId,
                      fromStatus: widget.report.status,
                      toStatus: _selectedStatus,
                      note: _noteCtrl.text.trim(),
                    );
                    if (!mounted) return;
                    navigator.pop();
                    widget.messenger?.showSnackBar(
                      SnackBar(
                        content: Text('Status updated to $_selectedStatus.'),
                      ),
                    );
                  } catch (e) {
                    if (mounted) {
                      setState(() => _saving = false);
                    }
                    final isPermissionError =
                        e.toString().contains('permission-denied');
                    widget.messenger?.showSnackBar(
                      SnackBar(
                        content: Text(
                          isPermissionError
                              ? 'Permission denied: publish the audit_logs rule in Firebase Console.'
                              : 'Failed to update status: $e',
                        ),
                      ),
                    );
                  }
                },
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return SmoothEntrance(
      durationMs: 360,
      slideOffsetY: 0.03,
      beginScale: 0.985,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  final String label;
  final String value;

  const _MetaRow({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: statusColors.mutedText,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyNoteRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;

  const _EmptyNoteRow({
    required this.icon,
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 13.5, color: color),
          ),
        ),
      ],
    );
  }
}

class _AdminPoliceEvidenceGallery extends StatefulWidget {
  final List<String> evidenceRefs;

  const _AdminPoliceEvidenceGallery({required this.evidenceRefs});

  @override
  State<_AdminPoliceEvidenceGallery> createState() =>
      _AdminPoliceEvidenceGalleryState();
}

class _AdminPoliceEvidenceGalleryState
    extends State<_AdminPoliceEvidenceGallery> {
  final EvidenceUploadService _evidenceService = EvidenceUploadService();
  late Future<List<Uint8List?>> _imagesFuture;

  @override
  void initState() {
    super.initState();
    _imagesFuture = _loadAll();
  }

  @override
  void didUpdateWidget(covariant _AdminPoliceEvidenceGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.evidenceRefs.join('|') != widget.evidenceRefs.join('|')) {
      _imagesFuture = _loadAll();
    }
  }

  Future<List<Uint8List?>> _loadAll() {
    if (widget.evidenceRefs.any(ReportImagePreview.isValidHttpUrl)) {
      return Future.value(const <Uint8List?>[]);
    }
    return Future.wait<Uint8List?>(
      widget.evidenceRefs.map(
        (ref) => _evidenceService.loadBytes(ref).catchError((_) => null),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final httpUrls = widget.evidenceRefs
        .where(ReportImagePreview.isValidHttpUrl)
        .toList();
    if (httpUrls.isNotEmpty) {
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: httpUrls.map((url) {
          return SizedBox(
            width: 140,
            height: 110,
            child: ReportImagePreview(
              url: url,
              height: 110,
              borderRadius: 8,
              fit: BoxFit.cover,
            ),
          );
        }).toList(),
      );
    }

    final statusColors = XRempitStatusColors.of(context);
    return FutureBuilder<List<Uint8List?>>(
      future: _imagesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          );
        }
        final items = (snapshot.data ?? const <Uint8List?>[])
            .whereType<Uint8List>()
            .where((b) => b.isNotEmpty)
            .toList();
        if (items.isEmpty) {
          return Text(
            '${widget.evidenceRefs.length} evidence attachment(s) recorded',
            style: TextStyle(
              fontSize: 12,
              color: statusColors.mutedText,
            ),
          );
        }
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: items.map((bytes) {
            return ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                bytes,
                width: 140,
                height: 110,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
