import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'fetch_report_service.dart';
import 'firestore_service.dart';

class CommentEntry {
  final String text;
  final String imageUrl;
  final String userId;
  final String username;
  final String role;
  final DateTime? timestamp;

  const CommentEntry({
    required this.text,
    this.imageUrl = '',
    this.userId = '',
    this.username = '',
    this.role = 'user',
    this.timestamp,
  });
}

bool isLawEnforcementCommentRole(String role) {
  final normalized = role.trim().toLowerCase();
  return normalized == 'police' ||
      normalized == 'law_enforcement' ||
      normalized == 'law enforcement' ||
      normalized == 'officer' ||
      normalized == 'admin';
}

String resolveCommentDisplayName(
  CommentEntry entry, {
  required bool isMine,
}) {
  if (isMine) return 'You';
  if (isLawEnforcementCommentRole(entry.role) && entry.username.isNotEmpty) {
    return entry.username;
  }
  return 'Civilian';
}

List<CommentEntry> parseCommentEntries(List<dynamic> rawComments) {
  final entries = <CommentEntry>[];
  for (final item in rawComments) {
    if (item is Map) {
      final map = Map<String, dynamic>.from(item);
      final text = map['text']?.toString().trim() ?? '';
      final imageUrl = extractReportImageUrl(map);
      if (text.isEmpty && imageUrl.isEmpty) continue;

      final rawTs = map['timestamp'];
      DateTime? parsedTs;
      if (rawTs is Timestamp) {
        parsedTs = rawTs.toDate();
      } else if (rawTs is DateTime) {
        parsedTs = rawTs;
      }

      final userId =
          (map['userId'] ?? map['UserID'] ?? map['uid'])?.toString().trim() ??
              '';
      final role =
          (map['role'] ?? map['userRole'])?.toString().trim() ?? 'user';
      final username =
          (map['username'] ??
                  map['Username'] ??
                  map['userName'] ??
                  map['name'])
              ?.toString()
              .trim() ??
              '';

      entries.add(
        CommentEntry(
          text: text,
          imageUrl: imageUrl,
          userId: userId,
          username: username,
          role: role,
          timestamp: parsedTs,
        ),
      );
    } else {
      final text = item?.toString().trim() ?? '';
      if (text.isNotEmpty) {
        entries.add(CommentEntry(text: text));
      }
    }
  }
  return entries;
}

bool isCurrentUserComment(CommentEntry entry, String? currentUserId) {
  final uid = currentUserId?.trim() ?? '';
  return uid.isNotEmpty && entry.userId.isNotEmpty && entry.userId == uid;
}

bool shouldShowCommentProfile(List<CommentEntry> comments, int index) {
  if (index <= 0 || index >= comments.length) return true;
  final prev = comments[index - 1];
  final curr = comments[index];

  if (prev.userId.isNotEmpty && curr.userId.isNotEmpty) {
    return prev.userId != curr.userId;
  }
  if (prev.userId.isNotEmpty || curr.userId.isNotEmpty) {
    return true;
  }
  if (prev.username.isNotEmpty && curr.username.isNotEmpty) {
    return prev.username.toLowerCase() != curr.username.toLowerCase();
  }
  return true;
}

Map<String, dynamic> buildCommentPayload(
  String commentText, {
  String imageURL = '',
  String userId = '',
  String username = '',
  String role = 'user',
  Object? timestamp,
}) {
  final cleanRole = role.trim().isEmpty ? 'user' : role.trim();
  final cleanName = isLawEnforcementCommentRole(cleanRole)
      ? (username.trim().isEmpty ? 'Officer' : username.trim())
      : 'Civilian';

  return {
    'imageURL': imageURL.trim(),
    'text': commentText.trim(),
    'timestamp': timestamp ?? Timestamp.now(),
    if (userId.trim().isNotEmpty) 'userId': userId.trim(),
    'role': cleanRole,
    'username': cleanName,
  };
}

Future<void> submitComment(
  String reportId,
  String commentText, {
  String imageURL = '',
  String? userId,
  String? username,
  String? role,
}) async {
  User? authUser;
  try {
    authUser = FirebaseAuth.instance.currentUser;
  } catch (_) {
    authUser = null;
  }

  final resolvedUid = (userId ?? authUser?.uid ?? '').trim();
  String resolvedName = (username ?? '').trim();
  String resolvedRole = (role ?? '').trim();

  if (resolvedUid.isNotEmpty && (resolvedName.isEmpty || resolvedRole.isEmpty)) {
    try {
      final userDoc =
          await firestoreDb.collection('users').doc(resolvedUid).get();
      final data = userDoc.data();
      if (resolvedRole.isEmpty) {
        resolvedRole = data?['role']?.toString().trim() ?? '';
      }
      if (resolvedName.isEmpty) {
        resolvedName = data?['name']?.toString().trim() ?? '';
      }
    } catch (_) {
      // Fallback cleanly to auth metadata if profile lookup fails.
    }
    if (resolvedName.isEmpty) {
      final displayName = authUser?.displayName?.trim() ?? '';
      final email = authUser?.email?.trim() ?? '';
      if (displayName.isNotEmpty) {
        resolvedName = displayName;
      } else if (email.contains('@')) {
        resolvedName = email.split('@').first;
      }
    }
  }

  final docRef = firestoreDb.collection('comments_reports').doc(reportId);
  final newComment = buildCommentPayload(
    commentText,
    imageURL: imageURL,
    userId: resolvedUid,
    username: resolvedName,
    role: resolvedRole.isEmpty ? 'user' : resolvedRole,
  );

  await docRef.set({
    'Comments': FieldValue.arrayUnion([newComment]),
  }, SetOptions(merge: true));
}
