import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../main.dart';
import '../Models/user_role.dart';
import '../Pages/login_register_screen.dart';
import '../Admins/admin_home.dart';
import '../Police/police_home_page.dart';
import '../Theme/app_theme.dart';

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
        final theme = Theme.of(context);
        final statusColors = XRempitStatusColors.of(context);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Account Setup'),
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
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.person_off_outlined,
                          size: 44,
                          color: statusColors.mutedText,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'User data not found',
                          style: theme.textTheme.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Your profile record is missing. Sign out and try signing in again.',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: statusColors.mutedText,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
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

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  late final Stream<User?> _authStream;
  String? _cachedUid;
  Stream<Map<String, dynamic>?>? _profileStream;

  @override
  void initState() {
    super.initState();
    _authStream = FirebaseAuth.instance.authStateChanges();
  }

  Stream<Map<String, dynamic>?> _getProfileStream(String uid) {
    if (_cachedUid != uid || _profileStream == null) {
      _cachedUid = uid;
      _profileStream = firestoreDb
          .collection('users')
          .doc(uid)
          .snapshots()
          .map((doc) => doc.exists ? doc.data() : null);
    }
    return _profileStream!;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder<User?>(
        stream: _authStream,
        builder: (context, authSnapshot) {
          final User? user = authSnapshot.data;
          final Widget screen;
          if (user != null) {
            screen = KeyedSubtree(
              key: ValueKey('signed_in_${user.uid}'),
              child: buildRoleRouteFromStream(
                profileStream: _getProfileStream(user.uid),
              ),
            );
          } else {
            _cachedUid = null;
            _profileStream = null;
            screen = const LogOrRegScreen(key: ValueKey('logged_out'));
          }

          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: screen,
          );
        },
      ),
    );
  }
}