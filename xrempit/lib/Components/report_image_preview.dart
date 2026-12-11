import 'package:flutter/material.dart';

import '../Theme/app_theme.dart';

class ReportImagePreview extends StatelessWidget {
  final String url;
  final double height;
  final double borderRadius;

  const ReportImagePreview({
    super.key,
    required this.url,
    this.height = 220,
    this.borderRadius = 10,
  });

  static bool isValidHttpUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);
    final trimmedUrl = url.trim();

    if (!isValidHttpUrl(trimmedUrl)) {
      return _ImageFallback(
        statusColors: statusColors,
        borderRadius: borderRadius,
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.network(
        trimmedUrl,
        height: height,
        width: double.infinity,
        fit: BoxFit.cover,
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
