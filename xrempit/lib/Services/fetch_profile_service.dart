import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firestore_service.dart';

class UserProfileDetails {
  final String username;
  final String course;
  final String emergencyContact;
  final String email;
  final String role;
  final String timeCreated;
  final String badgeNumber;
  final String station;
  final bool isVerifiedOfficer;

  UserProfileDetails({
    required this.username,
    required this.course,
    required this.emergencyContact,
    required this.email,
    this.role = 'user',
    required this.timeCreated,
    this.badgeNumber = '',
    this.station = '',
    this.isVerifiedOfficer = false,
  });

  factory UserProfileDetails.fromMap(Map<String, dynamic> data) {
    final rawCreatedAt = data['createdAt'];
    final String formattedDate = rawCreatedAt is Timestamp
        ? rawCreatedAt.toDate().toString()
        : (rawCreatedAt?.toString() ?? '');

    return UserProfileDetails(
      username: data['name']?.toString() ?? '',
      course: data['course']?.toString() ?? '',
      emergencyContact: data['emergency_contact']?.toString() ?? '',
      email: data['email']?.toString() ?? '',
      role: data['role']?.toString() ?? 'user',
      timeCreated: formattedDate,
      badgeNumber: data['badgeNumber']?.toString() ?? '',
      station: data['station']?.toString() ?? '',
      isVerifiedOfficer: data['isVerifiedOfficer'] == true,
    );
  }
}

Future<UserProfileDetails> fetchUserInfo(String uid) async {
  try {
    debugPrint("Fetching user info for UID: $uid");
    final doc = await firestoreDb
        .collection('users')
        .doc(uid)
        .get()
        .timeout(const Duration(seconds: 6));

    if (doc.exists) {
      return UserProfileDetails.fromMap(doc.data() ?? {});
    }
  } catch (e) {
    debugPrint("Error fetching user info: $e");
  }
  return UserProfileDetails(
    username: '',
    course: '',
    emergencyContact: '',
    email: '',
    timeCreated: '',
  );
}