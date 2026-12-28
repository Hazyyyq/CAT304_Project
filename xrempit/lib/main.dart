import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'firebase_options.dart';
import 'Admins/admin_home.dart';
import 'Components/dev_user_switcher.dart';
import 'Components/launch_splash_gate.dart';
import 'Components/xrempit_logo.dart';
import 'Police/police_home_page.dart';
import 'Routes/app_routes.dart';
import 'Services/auth_service.dart';
import 'Services/firestore_service.dart';
import 'Theme/app_theme.dart';
import 'Pages/user_profiles_screen.dart';
import 'Pages/report_screen.dart';
import 'Pages/report_list_screen.dart';
import 'Pages/heatmap_screen.dart';

/// Automatically enabled in local debug runs and disabled in release builds.
const bool kEnableDevMode = kDebugMode;
const bool kEnableDevUserSwitcher = kEnableDevMode;
const bool kEnableDevSimulateGps = kEnableDevMode;

final GlobalKey<NavigatorState> xrempitNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> xrempitMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  if (kIsWeb) {
    firestoreDb.settings = const Settings(
      webExperimentalAutoDetectLongPolling: true,
    );
  }
  runApp(const XRempitApp());
}

class XRempitApp extends StatelessWidget {
  const XRempitApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: appThemeMode,
      builder: (context, mode, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: xrempitNavigatorKey,
          scaffoldMessengerKey: xrempitMessengerKey,
          title: 'XRempit',
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          initialRoute: AppRoutes.auth,
          onGenerateRoute: _onGenerateRoute,
          builder: (context, child) {
            final Widget appChild = child ?? const SizedBox.shrink();
            final Widget content = kEnableDevMode
                ? ValueListenableBuilder<bool>(
                    valueListenable: devModeEnabled,
                    builder: (context, isDebugActive, _) {
                      return DevUserSwitcherOverlay(
                        enabled: kEnableDevUserSwitcher && isDebugActive,
                        simulateGpsEnabled:
                            kEnableDevSimulateGps && isDebugActive,
                        devModeAvailable: kEnableDevMode,
                        navigatorKey: xrempitNavigatorKey,
                        messengerKey: xrempitMessengerKey,
                        child: appChild,
                      );
                    },
                  )
                : appChild;
            return LaunchSplashGate(child: content);
          },
        );
      },
    );
  }

  Route<dynamic>? _onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case AppRoutes.auth:
        return MaterialPageRoute(
          builder: (_) => const AuthPage(),
        );

      case AppRoutes.home:
        return MaterialPageRoute(
          builder: (_) => const HomeScreen(),
        );

      case AppRoutes.heatmap:
        return MaterialPageRoute(
          builder: (_) => const HeatmapScreen(),
        );

      case AppRoutes.report:
        return MaterialPageRoute(
          builder: (_) => const ReportScreen(),
        );

      case AppRoutes.reportList:
        return MaterialPageRoute(
          builder: (_) => const ReportListScreen(),
        );

      case AppRoutes.profile:
        return MaterialPageRoute(
          builder: (_) => const UserProfilesScreen(),
        );

      case AppRoutes.policeHome:
        return MaterialPageRoute(
          builder: (_) => const PoliceHomePage(),
        );

      case AppRoutes.adminHome:
        return MaterialPageRoute(
          builder: (_) => const AdminHomePage(),
        );

      default:
        return MaterialPageRoute(
          builder: (_) => const AuthPage(),
        );
    }
  }
}

// ================= Home Screen =================
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _cachedUserId;
  Stream<DocumentSnapshot>? _userDocStream;

  Stream<DocumentSnapshot> _getUserStream(String uid) {
    if (_cachedUserId != uid || _userDocStream == null) {
      _cachedUserId = uid;
      _userDocStream = firestoreDb.collection('users').doc(uid).snapshots();
    }
    return _userDocStream!;
  }

  Future<void> _confirmSignOut() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );

    if (shouldLogout == true) {
      await FirebaseAuth.instance.signOut();
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Signed out successfully')),
      );
      navigator.pushNamedAndRemoveUntil(
        AppRoutes.auth,
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const XRempitBrandMark(
          iconSize: 28,
          fontSize: 20,
          lightText: true,
        ),
        actions: [
          const ThemeToggleButton(color: Color(0xFFF8FAFC)),
          IconButton(
            tooltip: 'Profile',
            onPressed: () {
              Navigator.pushNamed(context, AppRoutes.profile);
            },
            icon: const Icon(Icons.account_circle_outlined),
          ),
          IconButton(
            tooltip: 'Sign Out',
            icon: const Icon(Icons.logout),
            onPressed: _confirmSignOut,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              border: Border(
                bottom: BorderSide(color: statusColors.cardBorder),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: currentUser == null
                      ? Text(
                          'Hello, Guest',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                          overflow: TextOverflow.ellipsis,
                        )
                      : StreamBuilder<DocumentSnapshot>(
                          stream: _getUserStream(currentUser.uid),
                          builder: (context, snapshot) {
                            String username = 'User';
                            if (snapshot.hasData && snapshot.data!.exists) {
                              final userData = snapshot.data!.data()
                                  as Map<String, dynamic>?;
                              username =
                                  userData?['name']?.toString().trim().isNotEmpty ==
                                          true
                                      ? userData!['name'].toString()
                                      : 'User';
                            } else if (snapshot.connectionState ==
                                ConnectionState.waiting) {
                              username = '...';
                            }
                            return Text(
                              'Hello, $username',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.onSurface,
                              ),
                              overflow: TextOverflow.ellipsis,
                            );
                          },
                        ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: statusColors.radarAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: statusColors.radarAccent.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.map_outlined,
                        size: 14,
                        color: statusColors.radarAccent,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Live Map',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: statusColors.radarAccent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Expanded(
            child: HeatmapScreen(),
          ),
          HomeActionDock(
            onReportsPressed: () {
              Navigator.pushNamed(context, AppRoutes.reportList);
            },
            onReportSightingPressed: () {
              Navigator.pushNamed(context, AppRoutes.report);
            },
          ),
        ],
      ),
    );
  }
}

class HomeActionDock extends StatelessWidget {
  final VoidCallback onReportsPressed;
  final VoidCallback onReportSightingPressed;

  const HomeActionDock({
    super.key,
    required this.onReportsPressed,
    required this.onReportSightingPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(color: statusColors.cardBorder),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 12,
                        ),
                      ),
                      onPressed: onReportsPressed,
                      icon: const Icon(Icons.list_alt_rounded, size: 20),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Live Reports',
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                      ),
                      onPressed: onReportSightingPressed,
                      icon: const Icon(Icons.add_a_photo_outlined, size: 20),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Report Sighting',
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
