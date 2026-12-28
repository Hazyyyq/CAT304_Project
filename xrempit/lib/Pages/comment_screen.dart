import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../Components/comment_message_tile.dart';
import '../Components/report_image_preview.dart';
import '../Components/status_pill.dart';
import '../Services/comment_service.dart';
import '../Services/firestore_service.dart';
import '../Theme/app_theme.dart';

class CommentScreen extends StatefulWidget {
  final String reportId;
  final String title;
  final String imageUrl;
  final String status;
  final String location;
  final String description;
  final String reportedAt;
  final String? currentUserIdOverride;

  const CommentScreen({
    super.key,
    required this.reportId,
    required this.title,
    this.imageUrl = '',
    this.status = '',
    this.location = '',
    this.description = '',
    this.reportedAt = '',
    this.currentUserIdOverride,
  });

  @override
  State<CommentScreen> createState() => _CommentScreenState();
}

class _CommentScreenState extends State<CommentScreen> {
  final TextEditingController commentCtrl = TextEditingController();
  Stream<DocumentSnapshot>? _commentsStream;
  bool _isSubmitting = false;

  Stream<DocumentSnapshot>? _createCommentsStream(String reportId) {
    final cleanId = reportId.trim();
    if (cleanId.isEmpty) return null;
    return firestoreDb.collection('comments_reports').doc(cleanId).snapshots();
  }

  @override
  void initState() {
    super.initState();
    _commentsStream = _createCommentsStream(widget.reportId);
  }

  @override
  void didUpdateWidget(covariant CommentScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reportId != widget.reportId) {
      _commentsStream = _createCommentsStream(widget.reportId);
    }
  }

  @override
  void dispose() {
    commentCtrl.dispose();
    super.dispose();
  }

  Future<void> handleSubmit() async {
    if (_isSubmitting) return;
    final cleanReportId = widget.reportId.trim();
    final text = commentCtrl.text.trim();
    if (cleanReportId.isEmpty || text.isEmpty) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _isSubmitting = true);
    try {
      await submitComment(cleanReportId, text);
      if (mounted) {
        commentCtrl.clear();
      }
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Failed to submit comment: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final currentUserId = _resolveCurrentUserId();
    final showHeader = widget.imageUrl.trim().isNotEmpty ||
        widget.status.trim().isNotEmpty ||
        widget.location.trim().isNotEmpty ||
        widget.description.trim().isNotEmpty ||
        widget.reportedAt.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.title} (${widget.reportId})'),
        actions: const [
          ThemeToggleButton(color: Color(0xFFF8FAFC)),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              if (showHeader)
                CommentCaseHeader(
                  reportId: widget.reportId,
                  title: widget.title,
                  imageUrl: widget.imageUrl,
                  status: widget.status,
                  location: widget.location,
                  description: widget.description,
                  reportedAt: widget.reportedAt,
                ),
              Expanded(
                child: _commentsStream == null
                    ? Center(
                        child: Text(
                          'Comments unavailable for this report.',
                          style: TextStyle(color: statusColors.mutedText),
                        ),
                      )
                    : StreamBuilder<DocumentSnapshot>(
                        stream: _commentsStream,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  'Failed to load comments.',
                                  style:
                                      TextStyle(color: theme.colorScheme.error),
                                ),
                              ),
                            );
                          }

                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                    if (!snapshot.hasData || !snapshot.data!.exists) {
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.forum_outlined,
                              size: 42,
                              color: statusColors.mutedText,
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'No updates yet',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Share extra sighting details below.',
                              style: TextStyle(color: statusColors.mutedText),
                            ),
                          ],
                        ),
                      );
                    }

                    final data =
                        snapshot.data!.data() as Map<String, dynamic>? ?? {};
                    final rawComments =
                        data['Comments'] as List<dynamic>? ?? [];
                    final comments = parseCommentEntries(rawComments);

                    if (comments.isEmpty) {
                      return Center(
                        child: Text(
                          'No updates yet.',
                          style: TextStyle(color: statusColors.mutedText),
                        ),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.all(14),
                      itemCount: comments.length,
                      itemBuilder: (context, index) {
                        final entry = comments[index];
                        return CommentMessageTile(
                          entry: entry,
                          isMine: isCurrentUserComment(entry, currentUserId),
                          showProfile:
                              shouldShowCommentProfile(comments, index),
                        );
                      },
                    );
                  },
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(
                    top: BorderSide(color: statusColors.cardBorder),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: commentCtrl,
                          decoration: const InputDecoration(
                            hintText: 'Write additional information...',
                          ),
                          onSubmitted: (_) => handleSubmit(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: theme.colorScheme.secondary,
                          foregroundColor: theme.colorScheme.onSecondary,
                        ),
                        icon: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send_rounded),
                        onPressed: _isSubmitting ? null : handleSubmit,
                      ),
                    ],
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

class CommentCaseHeader extends StatelessWidget {
  final String reportId;
  final String title;
  final String imageUrl;
  final String status;
  final String location;
  final String description;
  final String reportedAt;

  const CommentCaseHeader({
    super.key,
    required this.reportId,
    required this.title,
    this.imageUrl = '',
    this.status = '',
    this.location = '',
    this.description = '',
    this.reportedAt = '',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final hasImage = imageUrl.trim().isNotEmpty;
    final hasStatus = status.trim().isNotEmpty;
    final hasDescription = description.trim().isNotEmpty;
    final hasLocation = location.trim().isNotEmpty;
    final hasTime = reportedAt.trim().isNotEmpty;

    final infoColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: statusColors.inputFill,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                reportId,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (hasStatus) StatusPill(status: status, type: title),
          ],
        ),
        if (hasDescription) ...[
          const SizedBox(height: 6),
          Text(
            description.trim(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
        if (hasLocation || hasTime) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                hasLocation
                    ? Icons.location_on_outlined
                    : Icons.access_time_outlined,
                size: 14,
                color: statusColors.mutedText,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  [
                    if (hasLocation) location.trim(),
                    if (hasTime) reportedAt.trim(),
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: statusColors.mutedText,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: statusColors.cardBorder),
        ),
      ),
      child: hasImage
          ? LayoutBuilder(
              builder: (context, constraints) {
                final thumbSize = constraints.maxWidth < 340 ? 78.0 : 96.0;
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
          : infoColumn,
    );
  }
}
