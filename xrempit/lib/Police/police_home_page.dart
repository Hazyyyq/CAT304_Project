import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../Components/xrempit_logo.dart';
import '../Theme/app_theme.dart';

class PoliceHomePage extends StatelessWidget {
  const PoliceHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const XRempitBrandMark(
              iconSize: 26,
              fontSize: 18,
              lightText: true,
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: statusColors.inProgress,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'POLICE',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
        ),
        actions: [
          const ThemeToggleButton(color: Color(0xFFF8FAFC)),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Sign Out',
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await FirebaseAuth.instance.signOut();
              messenger.showSnackBar(
                const SnackBar(content: Text('Signed out successfully')),
              );
            },
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.local_police_outlined,
                size: 52,
                color: statusColors.inProgress,
              ),
              const SizedBox(height: 12),
              const Text(
                'Police Action Hub',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'Incident triage workspace is wired for Code Part 2.',
                style: TextStyle(color: statusColors.mutedText),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
