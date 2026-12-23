import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../main.dart';
import '../Models/user_role.dart';
import '../Pages/login_register_screen.dart';
import '../Admins/admin_home.dart';
import '../Police/police_home_page.dart';

import 'firestore_service.dart';

Widget resolveHomeForRole(
  String? rawRole, {
  Widget Function()? civilianBuilder,
  Widget Function()? policeBuilder,
  Widget Function()? adminBuilder,
}) {
  switch (parseUserRole(rawRole)) {
    case UserRole.admin:
      return (adminBuilder ?? () => const AdminHomePage())();
    case UserRole.police:
      return (policeBuilder ?? () => const PoliceHomePage())();
    case UserRole.civilian:
      return (civilianBuilder ?? () => const HomeScreen())();
  }
}

Widget buildRoleRouteFromStream({
  required Stream<Map<String, dynamic>?> profileStream,
  Widget Function()? civilianBuilder,
  Widget Function()? policeBuilder,
  Widget Function()? adminBuilder,
  Future<void> Function()? onMissingProfileBack,
}) {
  return StreamBuilder<Map<String, dynamic>?>(
    stream: profileStream,
    builder: (context, docSnapshot) {
      if (docSnapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }

      final data = docSnapshot.data;
      if (data == null) {
        return Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: BackButton(
              onPressed: () async {
                if (onMissingProfileBack != null) {
                  await onMissingProfileBack();
                } else if (Navigator.canPop(context)) {
                  Navigator.pop(context);
                } else {
                  await FirebaseAuth.instance.signOut();
                }
              },
            ),
          ),
          body: const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('User data not found'),
                SizedBox(height: 16),
              ],
            ),
          ),
        );
      }

      return resolveHomeForRole(
        data['role']?.toString(),
        civilianBuilder: civilianBuilder,
        policeBuilder: policeBuilder,
        adminBuilder: adminBuilder,
      );
    },
  );
}

class AuthPage extends StatelessWidget {
  const AuthPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, authSnapshot) {
          if (authSnapshot.hasData) {
            final user = authSnapshot.data!;
            final profileStream = firestoreDb
                .collection('users')
                .doc(user.uid)
                .snapshots()
                .map((doc) => doc.exists ? doc.data() : null);
            return buildRoleRouteFromStream(profileStream: profileStream);
          } else {
            return const LogOrRegScreen();
          }
        },
      ),
    );
  }
}