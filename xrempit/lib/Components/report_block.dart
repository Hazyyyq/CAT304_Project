import 'package:flutter/material.dart';

import '../Pages/comment_screen.dart';
import '../Theme/app_theme.dart';
import 'report_image_preview.dart';
import 'status_pill.dart';

class ReportBlock extends StatelessWidget {
  final String title;
  final String reportId;
  final String description;
  final String date;
  final String status;
  final String location;
  final String time;
  final String type;
  final String imageUrl;

  const ReportBlock({
    super.key,
    required this.title,
    required this.reportId,
    required this.description,
    required this.date,
    required this.status,
    required this.location,
    required this.time,
    required this.type,
    this.imageUrl = '',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final hasImage = imageUrl.trim().isNotEmpty;
    final reportedAt = '$date · $time';

    final infoColumn = Column(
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
                reportId,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
            StatusPill(status: status, type: type),
          ],
        ),
        if (description.trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            description,
            style: TextStyle(
              fontSize: 14.5,
              height: 1.4,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.location_on_outlined,
              size: 16,
              color: statusColors.mutedText,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                location.trim().isEmpty ? 'GPS pin recorded' : location,
                style: TextStyle(
                  fontSize: 13,
                  color: statusColors.mutedText,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(
              Icons.access_time,
              size: 15,
              color: statusColors.mutedText,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                reportedAt,
                style: TextStyle(
                  fontSize: 12,
                  color: statusColors.mutedText,
                ),
              ),
            ),
          ],
        ),
      ],
    );

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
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
                      Expanded(child: infoColumn),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: thumbSize,
                        height: thumbSize,
                        child: ReportImagePreview(
                          url: imageUrl,
                          height: thumbSize,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ],
                  );
                },
              )
            else
              infoColumn,
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => CommentScreen(
                        reportId: reportId,
                        title: title,
                        imageUrl: imageUrl,
                        status: status,
                        location: location,
                        description: description,
                        reportedAt: reportedAt,
                      ),
                    ),
                  );
                },
                icon: Icon(
                  Icons.chat_bubble_outline,
                  size: 18,
                  color: theme.colorScheme.secondary,
                ),
                label: Text(
                  'Updates & Comments',
                  style: TextStyle(
                    color: theme.colorScheme.secondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
