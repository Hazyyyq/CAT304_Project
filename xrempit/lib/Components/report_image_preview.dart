import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../Theme/app_theme.dart';

class ReportImagePreview extends StatelessWidget {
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

  static Uint8List? tryDecodeDataImage(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('data:image/')) return null;
    final commaIdx = trimmed.indexOf(';base64,');
    if (commaIdx == -1) return null;
    final b64Part = trimmed.substring(commaIdx + ';base64,'.length).trim();
    if (b64Part.isEmpty) return null;

    try {
      final decoded = base64Decode(b64Part);
      return decoded.isEmpty ? null : decoded;
    } catch (_) {
      return null;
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
      height: height,
      decoration: BoxDecoration(
        color: statusColors.inputFill,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: statusColors.cardBorder),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            previewImage,
            if (expandable)
              Positioned(
                right: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.zoom_in_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Tap to zoom',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    if (!expandable) return framed;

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
    final trimmedUrl = url.trim();
    final memoryBytes = tryDecodeDataImage(trimmedUrl);

    if (memoryBytes != null) {
      return _buildFramedPreview(
        context: context,
        statusColors: statusColors,
        previewImage: Image.memory(
          memoryBytes,
          height: height,
          width: double.infinity,
          fit: fit,
          errorBuilder: (_, _, _) => _ImageFallback(
            statusColors: statusColors,
            borderRadius: borderRadius,
          ),
        ),
        fullImageBuilder: () => Image.memory(
          memoryBytes,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => _ImageFallback(
            statusColors: statusColors,
            borderRadius: borderRadius,
          ),
        ),
      );
    }

    if (!isValidHttpUrl(trimmedUrl)) {
      return _ImageFallback(
        statusColors: statusColors,
        borderRadius: borderRadius,
      );
    }

    return _buildFramedPreview(
      context: context,
      statusColors: statusColors,
      previewImage: Image.network(
        trimmedUrl,
        height: height,
        width: double.infinity,
        fit: fit,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Container(
            height: height,
            width: double.infinity,
            color: statusColors.inputFill,
            child: const Center(
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
          );
        },
        errorBuilder: (_, _, _) => _ImageFallback(
          statusColors: statusColors,
          borderRadius: borderRadius,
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
          borderRadius: borderRadius,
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
      child: Center(
        child: Text(
          'Unable to load image preview.',
          style: TextStyle(color: statusColors.mutedText),
        ),
      ),
    );
  }
}
