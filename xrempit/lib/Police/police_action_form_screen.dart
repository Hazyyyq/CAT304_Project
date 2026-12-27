import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../Models/police_action_report.dart';
import '../Models/police_case_status.dart';
import '../Pages/camera_screen.dart';
import '../Services/evidence_upload_service.dart';
import '../Services/fetch_profile_service.dart';
import '../Services/fetch_report_service.dart';
import '../Services/media_upload_service.dart';
import '../Services/police_action_service.dart';
import '../Theme/app_theme.dart';

typedef OfficerIdentity = ({String uid, String name, String badge});

class PoliceActionFormScreen extends StatefulWidget {
  final ReportDetails report;
  final PoliceActionService? actionService;
  final EvidenceUploadService? evidenceService;
  final Future<EvidenceItem?> Function()? onPickGallery;
  final Future<EvidenceItem?> Function()? onCaptureCamera;
  final Future<OfficerIdentity> Function()? officerLoader;

  const PoliceActionFormScreen({
    super.key,
    required this.report,
    this.actionService,
    this.evidenceService,
    this.onPickGallery,
    this.onCaptureCamera,
    this.officerLoader,
  });

  @override
  State<PoliceActionFormScreen> createState() => _PoliceActionFormScreenState();
}

class _PoliceActionFormScreenState extends State<PoliceActionFormScreen> {
  final TextEditingController _roadblockCtrl = TextEditingController();
  final TextEditingController _summaryCtrl = TextEditingController();
  final MediaUploadService _mediaService = MediaUploadService();
  final List<EvidenceItem> _evidenceItems = [];

  late CaseStatus _selectedStatus;
  late final PoliceActionService _actionService;
  late final EvidenceUploadService _evidenceService;

  bool _isSubmitting = false;
  bool _isPickingMedia = false;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _actionService = widget.actionService ?? PoliceActionService();
    _evidenceService = widget.evidenceService ?? EvidenceUploadService();
    final initial = parseCaseStatus(widget.report.status);
    _selectedStatus =
        initial == CaseStatus.pending ? CaseStatus.inProgress : initial;
  }

  @override
  void dispose() {
    _roadblockCtrl.dispose();
    _summaryCtrl.dispose();
    super.dispose();
  }

  Future<void> _attachItem(EvidenceItem? item) async {
    if (item == null || !mounted) return;
    final error = _evidenceService.validateItem(item);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error)),
      );
      return;
    }
    setState(() {
      _evidenceItems.add(item);
      _validationError = null;
    });
  }

  Future<void> _runMediaPick(Future<EvidenceItem?> Function() picker) async {
    if (_isSubmitting || _isPickingMedia) return;
    setState(() => _isPickingMedia = true);
    try {
      await _attachItem(await picker());
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not attach photo: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isPickingMedia = false);
      }
    }
  }

  Future<void> _pickFromGallery() {
    return _runMediaPick(() async {
      if (widget.onPickGallery != null) return widget.onPickGallery!();
      final picked = await _mediaService.pickImage(
        ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 70,
      );
      if (picked == null) return null;
      return EvidenceItem(name: picked.file.name, bytes: picked.bytes);
    });
  }

  Future<void> _captureFromCamera() {
    return _runMediaPick(() async {
      if (widget.onCaptureCamera != null) return widget.onCaptureCamera!();
      final captured = await Navigator.push<({Uint8List bytes, String name})>(
        context,
        MaterialPageRoute(
          builder: (_) => const CameraService(
            resolution: ResolutionPreset.medium,
          ),
        ),
      );
      if (captured == null) return null;
      return EvidenceItem(name: captured.name, bytes: captured.bytes);
    });
  }

  Future<OfficerIdentity> _loadOfficerIdentity() async {
    if (widget.officerLoader != null) {
      return widget.officerLoader!();
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('No signed-in officer session found.');
    }
    final profile = await fetchUserInfo(user.uid);
    final name = profile.username.trim().isNotEmpty
        ? profile.username.trim()
        : (user.email ?? 'Officer');
    return (
      uid: user.uid,
      name: name,
      badge: profile.badgeNumber.trim(),
    );
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    final status = _selectedStatus;
    final summary = _summaryCtrl.text.trim();
    final roadblock = _roadblockCtrl.text.trim();
    final itemsSnapshot = List<EvidenceItem>.of(_evidenceItems);

    final precheck = PoliceActionReport(
      id: '',
      reportDocId: widget.report.docId,
      reportCode: widget.report.reportId,
      officerUid: 'pending-check',
      officerName: '',
      officerBadge: '',
      status: status,
      actionSummary: summary,
      roadblockLocation: roadblock,
      evidenceRefs: List<String>.generate(
        itemsSnapshot.length,
        (i) => 'pending-$i',
      ),
      actionTakenAt: DateTime.now(),
    ).validate();

    if (precheck != null) {
      setState(() => _validationError = precheck);
      return;
    }

    for (final item in itemsSnapshot) {
      final itemError = _evidenceService.validateItem(item);
      if (itemError != null) {
        setState(() => _validationError = itemError);
        return;
      }
    }

    setState(() {
      _isSubmitting = true;
      _validationError = null;
    });

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    try {
      final officer = await _loadOfficerIdentity();
      final evidenceRefs = itemsSnapshot.isEmpty
          ? const <String>[]
          : await _evidenceService.uploadAll(
              reportDocId: widget.report.docId,
              items: itemsSnapshot,
            );

      final action = PoliceActionReport(
        id: '',
        reportDocId: widget.report.docId,
        reportCode: widget.report.reportId,
        officerUid: officer.uid,
        officerName: officer.name,
        officerBadge: officer.badge,
        status: status,
        actionSummary: summary,
        roadblockLocation: roadblock,
        evidenceRefs: evidenceRefs,
        actionTakenAt: DateTime.now(),
      );

      await _actionService.submitAction(action);

      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Police action submitted.')),
      );
      if (navigator.canPop()) {
        navigator.pop(true);
      } else {
        setState(() => _isSubmitting = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to submit action: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final displayId = widget.report.reportId.trim().isEmpty
        ? widget.report.docId
        : widget.report.reportId;

    return Scaffold(
      appBar: AppBar(
        title: Text('Action · $displayId'),
        actions: const [
          ThemeToggleButton(color: Color(0xFFF8FAFC)),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Update Case Status',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: policeActionStatuses.map((status) {
                  final selected = _selectedStatus == status;
                  final isDark = theme.brightness == Brightness.dark;
                  final statusColor =
                      statusColors.colorForStatus(status.firestoreValue);
                  return ChoiceChip(
                    label: Text(status.firestoreValue),
                    selected: selected,
                    backgroundColor: statusColors.inputFill,
                    selectedColor:
                        statusColor.withValues(alpha: isDark ? 0.22 : 0.14),
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: selected
                          ? statusColor
                          : theme.colorScheme.onSurface,
                    ),
                    side: BorderSide(
                      color:
                          selected ? statusColor : statusColors.cardBorder,
                    ),
                    onSelected: _isSubmitting
                        ? null
                        : (_) {
                            setState(() {
                              _selectedStatus = status;
                              _validationError = null;
                            });
                          },
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const Text(
                    'Visual Evidence',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _selectedStatus == CaseStatus.resolved
                        ? '(Required for Resolved)'
                        : '(Optional)',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: _selectedStatus == CaseStatus.resolved
                          ? theme.colorScheme.primary
                          : statusColors.mutedText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed:
                        (_isSubmitting || _isPickingMedia) ? null : _captureFromCamera,
                    icon: const Icon(Icons.camera_alt_outlined, size: 18),
                    label: const Text('Take Photo'),
                  ),
                  OutlinedButton.icon(
                    onPressed:
                        (_isSubmitting || _isPickingMedia) ? null : _pickFromGallery,
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text('Choose from Gallery'),
                  ),
                ],
              ),
              if (_evidenceItems.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: List.generate(_evidenceItems.length, (index) {
                    final item = _evidenceItems[index];
                    return Chip(
                      avatar: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Image.memory(
                          item.bytes,
                          width: 24,
                          height: 24,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.image_outlined, size: 18),
                        ),
                      ),
                      label: Text(
                        item.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onDeleted: _isSubmitting
                          ? null
                          : () {
                              setState(() => _evidenceItems.removeAt(index));
                            },
                    );
                  }),
                ),
              ],
              const SizedBox(height: 18),
              TextField(
                key: const Key('roadblock_location_field'),
                controller: _roadblockCtrl,
                enabled: !_isSubmitting,
                decoration: const InputDecoration(
                  labelText: 'Roadblock / Operation Location (Optional)',
                  prefixIcon: Icon(Icons.pin_drop_outlined, size: 20),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('action_summary_field'),
                controller: _summaryCtrl,
                enabled: !_isSubmitting,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Official Action Summary',
                  hintText:
                      'Describe patrol response, roadblock outcome, or enforcement notes...',
                  alignLabelWithHint: true,
                ),
              ),
              if (_validationError != null) ...[
                const SizedBox(height: 12),
                Text(
                  _validationError!,
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isSubmitting ? null : _submit,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_outlined, size: 18),
                  label: Text(
                    _isSubmitting ? 'Submitting...' : 'Submit Official Action',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
