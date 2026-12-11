import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Services/comment_service.dart';
import '../Theme/app_theme.dart';
import 'report_image_preview.dart';

class CommentMessageTile extends StatelessWidget {
  final CommentEntry entry;
  final bool isMine;
  final bool showProfile;

  const CommentMessageTile({
    super.key,
    required this.entry,
    required this.isMine,
    required this.showProfile,
  });

  static const double _avatarSize = 34;
  static const double _avatarGap = 8;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final isLawEnforcement = isLawEnforcementCommentRole(entry.role);
    final senderLabel = resolveCommentDisplayName(entry, isMine: isMine);

    final avatarColor = isMine
        ? theme.colorScheme.primary
        : isLawEnforcement
            ? statusColors.solved
            : theme.colorScheme.secondary;

    final avatarWidget = showProfile
        ? CircleAvatar(
            radius: _avatarSize / 2,
            backgroundColor: avatarColor.withValues(alpha: 0.14),
            child: Icon(
              isLawEnforcement
                  ? Icons.local_police_outlined
                  : Icons.person_outline,
              size: 18,
              color: avatarColor,
            ),
          )
        : const SizedBox(width: _avatarSize);

    final bubbleColor = isMine
        ? theme.colorScheme.secondary.withValues(alpha: isDark ? 0.24 : 0.11)
        : theme.colorScheme.surface;

    final bubbleBorderColor = isMine
        ? theme.colorScheme.secondary.withValues(alpha: 0.35)
        : statusColors.cardBorder;

    final formattedTime = entry.timestamp != null
        ? DateFormat('HH:mm').format(entry.timestamp!)
        : null;

    final bubbleColumn = Flexible(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          crossAxisAlignment:
              isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (showProfile) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 4, left: 2, right: 2),
                child: Text(
                  senderLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: statusColors.mutedText,
                  ),
                ),
              ),
            ],
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(isMine || !showProfile ? 14 : 4),
                  topRight: Radius.circular(!isMine || !showProfile ? 14 : 4),
                  bottomLeft: const Radius.circular(14),
                  bottomRight: const Radius.circular(14),
                ),
                border: Border.all(color: bubbleBorderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (entry.imageUrl.isNotEmpty) ...[
                    ReportImagePreview(
                      url: entry.imageUrl,
                      height: 160,
                      borderRadius: 8,
                    ),
                    if (entry.text.isNotEmpty) const SizedBox(height: 8),
                  ],
                  if (entry.text.isNotEmpty)
                    Text(
                      entry.text,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.35,
                      ),
                    ),
                  if (formattedTime != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      formattedTime,
                      style: TextStyle(
                        fontSize: 11,
                        color: statusColors.mutedText,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: showProfile ? 10 : 6),
      child: Row(
        mainAxisAlignment:
            isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: isMine
            ? [
                bubbleColumn,
                const SizedBox(width: _avatarGap),
                avatarWidget,
              ]
            : [
                avatarWidget,
                const SizedBox(width: _avatarGap),
                bubbleColumn,
              ],
      ),
    );
  }
}
