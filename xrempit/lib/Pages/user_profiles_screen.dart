import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import '../Services/fetch_profile_service.dart';
import '../Services/firestore_service.dart';
import '../Components/profile_block.dart';

class UserProfilesScreen extends StatefulWidget {
  const UserProfilesScreen({super.key});

  @override
  State<UserProfilesScreen> createState() => _UserProfilesScreenState();
}

class _UserProfilesScreenState extends State<UserProfilesScreen> {
  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text('User Profile'),
      ),
      body: user == null
          ? const Center(child: Text('Not signed in'))
          : StreamBuilder<DocumentSnapshot>(
              stream: firestoreDb.collection('users').doc(user.uid).snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                } else if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                } else if (!snapshot.hasData || !snapshot.data!.exists) {
                  return const Center(child: Text('No user data found'));
                }

                final data =
                    snapshot.data!.data() as Map<String, dynamic>? ?? {};
                final userInfo = UserProfileDetails.fromMap(data);
                final createdDate = DateTime.tryParse(userInfo.timeCreated);
                final formattedTimestamp = createdDate != null
                    ? DateFormat('dd/MM/yyyy \'at\' HH:mm:ss')
                        .format(createdDate)
                    : 'Unknown';

                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.account_circle, size: 100),
                        const SizedBox(height: 24),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20.0),
                          child: Column(
                            children: [
                              ProfileBlock(
                                text: 'Username',
                                detailsText: userInfo.username,
                                typeDetails: 'name',
                                isEditable: true,
                              ),
                              ProfileBlock(
                                text: "Course",
                                detailsText: userInfo.course,
                                typeDetails: 'course',
                                isEditable: true,
                              ),
                              ProfileBlock(
                                text: "Emergency Contact",
                                detailsText: userInfo.emergencyContact,
                                typeDetails: 'emergency_contact',
                                isEditable: true,
                              ),
                              ProfileBlock(
                                text: "Email",
                                detailsText: userInfo.email,
                                typeDetails: 'email',
                                isEditable: false,
                              ),
                              ProfileBlock(
                                text: "Account Created On",
                                detailsText: formattedTimestamp,
                                typeDetails: 'createdAt',
                                isEditable: false,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 32),
                        ElevatedButton(
                          onPressed: () async {
                            final navigator = Navigator.of(context);
                            await FirebaseAuth.instance.signOut();
                            if (mounted) {
                              navigator.popUntil((route) => route.isFirst);
                            }
                          },
                          child: const Text('Logout'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
