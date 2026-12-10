import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../Services/comment_service.dart';
import '../Services/firestore_service.dart';
import '../Theme/app_theme.dart';

class CommentScreen extends StatefulWidget {
  final String reportId;
  final String title;

  const CommentScreen({
    super.key,
    required this.reportId,
    required this.title,
  });

  @override
  State<CommentScreen> createState() => _CommentScreenState();
}

class _CommentScreenState extends State<CommentScreen> {
  final TextEditingController commentCtrl = TextEditingController();

  @override
  void dispose() {
    commentCtrl.dispose();
    super.dispose();
  }

  Future<void> handleSubmit() async {
    final text = commentCtrl.text.trim();
    if (text.isEmpty) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await submitComment(widget.reportId, text);
      if (mounted) {
        commentCtrl.clear();
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to submit comment: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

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
              Expanded(
                child: StreamBuilder<DocumentSnapshot>(
                  stream: firestoreDb
                      .collection('comments_reports')
                      .doc(widget.reportId)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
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
                    final comments = rawComments
                        .map((item) {
                          if (item is Map) {
                            return item['text']?.toString() ?? '';
                          }
                          return item?.toString() ?? '';
                        })
                        .where((text) => text.isNotEmpty)
                        .toList();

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
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: theme.colorScheme.secondary
                                  .withValues(alpha: 0.14),
                              child: Icon(
                                Icons.person_outline,
                                color: theme.colorScheme.secondary,
                              ),
                            ),
                            title: Text(
                              comments[index],
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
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
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.send_rounded),
                        onPressed: handleSubmit,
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
