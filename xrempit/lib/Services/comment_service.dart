import 'package:cloud_firestore/cloud_firestore.dart';
import 'firestore_service.dart';

Future<void> submitComment(
  String reportId,
  String commentText, {
  String imageURL = '',
}) async {
  final docRef = firestoreDb
      .collection('comments_reports')
      .doc(reportId);

  final newComment = {
    'imageURL': imageURL,
    'text': commentText,
    'timestamp': Timestamp.now(),
  };

  await docRef.set({
    'Comments': FieldValue.arrayUnion([newComment]),
  }, SetOptions(merge: true)
);
}