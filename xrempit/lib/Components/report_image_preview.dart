import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../Services/evidence_upload_service.dart';
import '../Services/report_media_service.dart';
import '../Theme/app_theme.dart';

class ReportImagePreview extends StatefulWidget {
  final String url;
  final double height;
  final double borderRadius;
  final BoxFit fit;
  final bool expandable;

  const ReportImagePreview({
    super.key,
    required this.url,
    this.height = 360,
    this.borderRadius = 10,
    this.fit = BoxFit.contain,
    this.expandable = true,
  });

  static bool isValidHttpUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  static Uint8List? tryDecodeDataImage(String raw) =>
      ReportMediaService.decodeDataImage(raw);

  static bool isOffloadedMediaRef(String raw) {
    final trimmed = raw.trim();
    return ReportMediaService.isMediaRef(trimmed) ||
        trimmed.startsWith(FirestoreEvidenceStore.refPrefix);
  }

  @override
  State<ReportImagePreview> createState() => _ReportImagePreviewState();
}

class _ReportImagePreviewState extends State<ReportImagePreview> {
  Uint8List? _cachedMemoryBytes;
  Future<Uint8List?>? _remoteBytesFuture;

  @override
  void initState() {
    super.initState();
    _syncSource();
  }

  @override
  void didUpdateWidget(covariant ReportImagePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _syncSource();
    }
  }

  void _syncSource() {
    final trimmed = widget.url.trim();
    _cachedMemoryBytes = ReportImagePreview.tryDecodeDataImage(trimmed) ??
        ReportMediaService.getCachedBytes(trimmed);
    if (_cachedMemoryBytes == null &&
        ReportImagePreview.isOffloadedMediaRef(trimmed)) {
      _remoteBytesFuture = ReportMediaService().loadMediaBytes(trimmed);
    } else {
      _remoteBytesFuture = null;
    }
  }

  void _openFullScreenViewer(BuildContext context, Widget fullImage) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (dialogContext) {
        return Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: InteractiveViewer(
                    minScale: 0.5,
                    maxScale: 5.0,
                    child: Center(child: fullImage),
                  ),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFramedPreview({
    required BuildContext context,
    required XRempitStatusColors statusColors,
    required Widget previewImage,
    required Widget Function() fullImageBuilder,
  }) {
    final framed = Container(
      width: double.infinity,
      height: widget.height,
      decoration: BoxDecoration(
        color: statusColors.inputFill,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        border: Border.all(color: statusColors.cardBorder),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            previewImage,
            if (widget.expandable)
              Positioned(
                right: 6,
                bottom: 6,
                child: Container(
                  padding: widget.height >= 140
                      ? const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        )
                      : const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.zoom_in_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                      if (widget.height >= 140) ...[
                        const SizedBox(width: 4),
                        const Text(
                          'Tap to zoom',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    if (!widget.expandable) return framed;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => _openFullScreenViewer(context, fullImageBuilder()),
        child: framed,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);
    final trimmedUrl = widget.url.trim();
    final memoryBytes = _cachedMemoryBytes;

    if (memoryBytes != null) {
      return _buildMemoryPreview(statusColors, memoryBytes);
    }

    if (_remoteBytesFuture != null) {
      return FutureBuilder<Uint8List?>(
        future: _remoteBytesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Container(
              height: widget.height,
              width: double.infinity,
              decoration: BoxDecoration(
                color: statusColors.inputFill,
                borderRadius: BorderRadius.circular(widget.borderRadius),
                border: Border.all(color: statusColors.cardBorder),
              ),
              child: const Center(
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            );
          }
          final loadedBytes = snapshot.data;
          if (loadedBytes == null || loadedBytes.isEmpty) {
            return _ImageFallback(
              statusColors: statusColors,
              borderRadius: widget.borderRadius,
            );
          }
          return _buildMemoryPreview(statusColors, loadedBytes);
        },
      );
    }

    if (!ReportImagePreview.isValidHttpUrl(trimmedUrl)) {
      return _ImageFallback(
        statusColors: statusColors,
        borderRadius: widget.borderRadius,
      );
    }

    return _buildFramedPreview(
      context: context,
      statusColors: statusColors,
      previewImage: Image.network(
        trimmedUrl,
        height: widget.height,
        width: double.infinity,
        fit: widget.fit,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Container(
            height: widget.height,
            width: double.infinity,
            color: statusColors.inputFill,
            child: const Center(
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
          );
        },
        errorBuilder: (_, _, _) => _ImageFallback(
          statusColors: statusColors,
          borderRadius: widget.borderRadius,
        ),
      ),
      fullImageBuilder: () => Image.network(
        trimmedUrl,
        fit: BoxFit.contain,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return const Center(
            child: CircularProgressIndicator(strokeWidth: 2.2),
          );
        },
        errorBuilder: (_, _, _) => _ImageFallback(
          statusColors: statusColors,
          borderRadius: widget.borderRadius,
        ),
      ),
    );
  }

  Widget _buildMemoryPreview(
    XRempitStatusColors statusColors,
    Uint8List memoryBytes,
  ) {
    final decodeWidth = (widget.height * 2.5).clamp(240, 1080).round();
    return _buildFramedPreview(
      context: context,
      statusColors: statusColors,
      previewImage: Image.memory(
        memoryBytes,
        height: widget.height,
        width: double.infinity,
        cacheWidth: decodeWidth,
        fit: widget.fit,
        gaplessPlayback: true,
        filterQuality: FilterQuality.low,
        errorBuilder: (_, _, _) => _ImageFallback(
          statusColors: statusColors,
          borderRadius: widget.borderRadius,
        ),
      ),
      fullImageBuilder: () => Image.memory(
        memoryBytes,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _ImageFallback(
          statusColors: statusColors,
          borderRadius: widget.borderRadius,
        ),
      ),
    );
  }
}

class _ImageFallback extends StatelessWidget {
  final XRempitStatusColors statusColors;
  final double borderRadius;

  const _ImageFallback({
    required this.statusColors,
    required this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 100,
      width: double.infinity,
      decoration: BoxDecoration(
        color: statusColors.inputFill,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Center(
          child: Text(
            'Unable to load image preview.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: statusColors.mutedText),
          ),
        ),
      ),
    );
  }
}
