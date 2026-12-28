import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../Components/button_mng.dart';
import '../Components/hotspot_detail_sheet.dart';
import '../Components/smooth_motion.dart';
import '../Components/text_file_mng.dart';
import '../Police/police_triage_utils.dart';
import '../Services/ai_detection_service.dart';
import '../Services/fetch_location_service.dart';
import '../Services/fetch_profile_service.dart';
import '../Services/type_report_counter_service.dart';
import '../Services/firestore_service.dart';
import '../Services/media_upload_service.dart';
import '../Services/report_media_service.dart';
import '../Theme/app_theme.dart';
import 'camera_screen.dart';
import 'heatmap_screen.dart';

String? validateReportSubmission({
  required Uint8List? imageBytes,
}) {
  if (imageBytes == null || imageBytes.isEmpty) {
    return 'Please attach or capture an incident photo before submitting.';
  }
  return null;
}

class ReportScreen extends StatefulWidget {
  final Future<Position?> Function()? locationFetcher;
  final String? currentUserIdOverride;

  const ReportScreen({
    super.key,
    this.locationFetcher,
    this.currentUserIdOverride,
  });

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  static const List<String> _categories = [
    'Illegal Racing',
    'Gathering',
    'Accident',
    'Other',
  ];

  String category = 'Illegal Racing';

  final TextEditingController detailsCtrl = TextEditingController();
  final TextEditingController locCtrl = TextEditingController();

  final MediaUploadService _mediaService = MediaUploadService();
  final AiDetectionService _aiService = AiDetectionService(
    timeout: const Duration(seconds: 4),
  );
  final ReportMediaService _reportMediaService = ReportMediaService();
  Uint8List? selectedImageBytes;
  String? selectedImageName;

  bool isLoading = false;

  Future<void> _pickFromGallery() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final result = await _mediaService.pickImage(
        ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 70,
      );
      if (result != null && mounted) {
        setState(() {
          selectedImageBytes = result.bytes;
          selectedImageName = result.file.name;
        });
      }
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Could not select photo: $e')),
      );
    }
  }

  Future<void> _openCamera() async {
    final result = await Navigator.push<({Uint8List bytes, String name})>(
      context,
      MaterialPageRoute(builder: (_) => const CameraService()),
    );

    if (result != null && mounted) {
      setState(() {
        selectedImageBytes = result.bytes;
        selectedImageName = result.name;
      });
    }
  }

  @override
  void dispose() {
    detailsCtrl.dispose();
    locCtrl.dispose();
    super.dispose();
  }

  Future<void> addReport(
    String userName,
    String userId,
    String type,
    String details,
    String location,
    String reportId, {
    required GeoPoint geoPoint,
    String imageURL = '',
    String scannedImageURL = '',
    List<String> aiViolations = const [],
  }) async {
    if (!hasValidGeoPoint(geoPoint) ||
        !isValidMapLatLng(geoPoint.latitude, geoPoint.longitude)) {
      throw StateError('Valid GPS location is required to submit a report.');
    }

    await firestoreDb.collection('reports').add({
      'Details': details,
      'ID': reportId,
      'Location': location,
      'GeoPoint': geoPoint,
      'Status': 'Pending',
      'Time': FieldValue.serverTimestamp(),
      'Type': type,
      'Username': userName,
      'UserID': userId,
      if (imageURL.isNotEmpty) 'imageURL': imageURL,
      if (scannedImageURL.isNotEmpty) 'scannedImageURL': scannedImageURL,
      if (aiViolations.isNotEmpty) 'aiViolations': aiViolations,
    }).timeout(const Duration(seconds: 12));

    debugPrint('Report submitted successfully.');
  }

  void _showDialogMessage(
    String title,
    String message, {
    Uint8List? previewBytes,
  }) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) => ReportSubmissionDialog(
        title: title,
        message: message,
        previewBytes: previewBytes,
      ),
    );
  }

  String? _resolveCurrentUserId() {
    if (widget.currentUserIdOverride != null) {
      return widget.currentUserIdOverride;
    }
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  Future<void> submitReport(
    String category,
    String details,
    String location,
  ) async {
    if (isLoading) return;

    final validationError = validateReportSubmission(
      imageBytes: selectedImageBytes,
    );
    if (validationError != null) {
      _showDialogMessage('Photo Required', validationError);
      return;
    }

    final userId = _resolveCurrentUserId();
    if (userId == null || userId.trim().isEmpty) {
      _showDialogMessage('Error', 'Please sign in before submitting a report.');
      return;
    }

    setState(() => isLoading = true);

    try {
      final locDetails = widget.locationFetcher != null
          ? await widget.locationFetcher!()
          : await getCurrentLocation();

      if (locDetails == null ||
          !isValidMapLatLng(locDetails.latitude, locDetails.longitude)) {
        if (!mounted) return;
        _showDialogMessage(
          'Location Required',
          'Please enable GPS / Location permission on your device before submitting a report.',
        );
        return;
      }

      final geoPoint = GeoPoint(locDetails.latitude, locDetails.longitude);
      final originalPreviewBytes = selectedImageBytes;
      String scannedDataUrl = '';
      List<String> aiViolations = const [];
      bool aiOffline = false;

      Future<void> processImage() async {
        if (originalPreviewBytes == null) return;
        try {
          final aiResult =
              await _aiService.analyzeImageBytes(originalPreviewBytes);
          scannedDataUrl = aiResult.annotatedImageDataUrl.trim();
          aiViolations = aiResult.violations;
        } catch (e) {
          debugPrint('AI scan skipped: $e');
          aiOffline = true;
        }
      }

      final userInfoFuture = fetchUserInfo(userId);
      final reportIdFuture = generateCustomReportId(category);
      await Future.wait([
        processImage(),
        userInfoFuture,
        reportIdFuture,
      ], eagerError: true);

      final userInfo = await userInfoFuture;
      final reportId = await reportIdFuture;

      final imageURL = originalPreviewBytes != null
          ? await _reportMediaService.uploadImageBytes(
              originalPreviewBytes,
              reportId: reportId,
              kind: 'original',
            )
          : '';
      String scannedImageURL = '';
      if (scannedDataUrl.isNotEmpty) {
        try {
          scannedImageURL = await _reportMediaService.storeImageDataUrl(
            scannedDataUrl,
            reportId: reportId,
            kind: 'scanned',
          );
        } catch (e) {
          debugPrint('Scanned image upload skipped: $e');
        }
      }

      await addReport(
        userInfo.username,
        userId,
        category,
        details,
        location,
        reportId,
        geoPoint: geoPoint,
        imageURL: imageURL,
        scannedImageURL: scannedImageURL,
        aiViolations: aiViolations,
      );

      final previewBytes = originalPreviewBytes;

      if (!mounted) return;
      detailsCtrl.clear();
      locCtrl.clear();
      setState(() {
        selectedImageBytes = null;
        selectedImageName = null;
      });
      final summaryBuffer = StringBuffer('Sighting $reportId has been logged.');
      if (aiViolations.isNotEmpty) {
        summaryBuffer.write('\n\nDetected violations: ${aiViolations.join(', ')}');
      } else if (aiOffline) {
        summaryBuffer.write(
          '\n\nNote: AI server was unreachable, so AI violation scanning was skipped.',
        );
      }
      _showDialogMessage(
        'Report Submitted',
        summaryBuffer.toString(),
        previewBytes: previewBytes,
      );
    } catch (e) {
      debugPrint('Error submitting report: $e');
      if (!mounted) return;
      _showDialogMessage('Submission Error', 'Failed to submit report: $e');
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Report Sighting'),
        actions: const [
          ThemeToggleButton(color: Color(0xFFF8FAFC)),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: SmoothEntrance(
              child: Card(
                child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Incident Photo (Required)',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'A photo and enabled GPS location are required to submit a sighting report.',
                      style: TextStyle(
                        fontSize: 13,
                        color: statusColors.mutedText,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 12,
                              ),
                            ),
                            onPressed: isLoading ? null : _openCamera,
                            icon: const Icon(Icons.camera_alt_outlined, size: 19),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Take Photo',
                                maxLines: 1,
                                softWrap: false,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 12,
                              ),
                            ),
                            onPressed: isLoading ? null : _pickFromGallery,
                            icon: const Icon(
                              Icons.photo_library_outlined,
                              size: 19,
                            ),
                            label: Text(
                              selectedImageName ?? 'Gallery',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (selectedImageBytes != null) ...[
                      const SizedBox(height: 14),
                      Stack(
                        children: [
                          Container(
                            width: double.infinity,
                            height: 300,
                            decoration: BoxDecoration(
                              color: statusColors.inputFill,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: statusColors.cardBorder,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.memory(
                                selectedImageBytes!,
                                width: double.infinity,
                                height: 300,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: IconButton.filled(
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.black54,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: isLoading
                                  ? null
                                  : () {
                                      setState(() {
                                        selectedImageBytes = null;
                                        selectedImageName = null;
                                      });
                                    },
                              icon: const Icon(Icons.close, size: 18),
                              tooltip: 'Remove photo',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'AI violation tags will be scanned automatically with your YOLO model (Gemini fallback).',
                        style: TextStyle(
                          fontSize: 12,
                          color: statusColors.mutedText,
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    Text(
                      'Category',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _categories.map((item) {
                        final selected = category == item;
                        final isDark = theme.brightness == Brightness.dark;
                        final chipColor = HotspotDetailSheet.colorForType(
                          item,
                          brightness: theme.brightness,
                        );
                        return ChoiceChip(
                          label: Text(item),
                          selected: selected,
                          backgroundColor: statusColors.inputFill,
                          selectedColor:
                              chipColor.withValues(alpha: isDark ? 0.22 : 0.14),
                          labelStyle: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: selected
                                ? chipColor
                                : theme.colorScheme.onSurface,
                          ),
                          side: BorderSide(
                            color: selected
                                ? chipColor
                                : statusColors.cardBorder,
                          ),
                          onSelected: isLoading
                              ? null
                              : (isSelected) {
                                  if (isSelected) {
                                    setState(() => category = item);
                                  }
                                },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                    TextFieldMng(
                      controller: detailsCtrl,
                      obscureText: false,
                      hintText: 'Describe incident (Optional)',
                      prefixIcon: Icons.notes_outlined,
                    ),
                    const SizedBox(height: 14),
                    TextFieldMng(
                      controller: locCtrl,
                      obscureText: false,
                      hintText: 'Landmark or road name (Optional)',
                      prefixIcon: Icons.location_on_outlined,
                    ),
                    const SizedBox(height: 24),
                    ButtonMng(
                      onTap: () => submitReport(
                        category,
                        detailsCtrl.text.trim(),
                        locCtrl.text.trim(),
                      ),
                      text: 'Submit Report',
                      isLoading: isLoading,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class ReportSubmissionDialog extends StatelessWidget {
  final String title;
  final String message;
  final Uint8List? previewBytes;

  const ReportSubmissionDialog({
    super.key,
    required this.title,
    required this.message,
    this.previewBytes,
  });

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);
    final hasImage = previewBytes != null && previewBytes!.isNotEmpty;

    return AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message),
            if (hasImage) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 200),
                decoration: BoxDecoration(
                  color: statusColors.inputFill,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: statusColors.cardBorder),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    previewBytes!,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        ElevatedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    );
  }
}
