import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../Routes/app_routes.dart';
import '../Theme/app_theme.dart';

const String kDevUsersAssetPath = 'assets/dev/dev_users.local.json';

final ValueNotifier<bool> devModeEnabled = ValueNotifier<bool>(false);

class DevUserPreset {
  final String id;
  final String label;
  final String roleLabel;
  final String email;
  final String password;

  const DevUserPreset({
    required this.id,
    required this.label,
    required this.roleLabel,
    required this.email,
    required this.password,
  });

  bool get hasCredentials =>
      email.trim().isNotEmpty && password.isNotEmpty;

  factory DevUserPreset.fromJson(Map<String, dynamic> json) {
    return DevUserPreset(
      id: json['id']?.toString().trim() ?? '',
      label: json['label']?.toString().trim() ?? 'User',
      roleLabel: json['roleLabel']?.toString().trim() ?? 'User',
      email: json['email']?.toString().trim() ?? '',
      password: json['password']?.toString() ?? '',
    );
  }
}

const List<DevUserPreset> defaultDevUserPresets = [
  DevUserPreset(
    id: 'civilian_1',
    label: 'Civilian 1',
    roleLabel: 'Civilian',
    email: '',
    password: '',
  ),
  DevUserPreset(
    id: 'civilian_2',
    label: 'Civilian 2',
    roleLabel: 'Civilian',
    email: '',
    password: '',
  ),
  DevUserPreset(
    id: 'police',
    label: 'Police Officer',
    roleLabel: 'Police',
    email: '',
    password: '',
  ),
  DevUserPreset(
    id: 'admin',
    label: 'Admin HQ',
    roleLabel: 'Admin',
    email: '',
    password: '',
  ),
];

List<DevUserPreset> parseDevUserPresets(String rawJson) {
  try {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) return defaultDevUserPresets;
    final rawList = decoded['presets'];
    if (rawList is! List) return defaultDevUserPresets;
    final parsed = rawList
        .whereType<Map>()
        .map((item) => DevUserPreset.fromJson(Map<String, dynamic>.from(item)))
        .where((p) => p.label.isNotEmpty)
        .toList();
    return parsed.isEmpty ? defaultDevUserPresets : parsed;
  } catch (_) {
    return defaultDevUserPresets;
  }
}

class DevUserSwitcherOverlay extends StatefulWidget {
  final bool enabled;
  final bool simulateGpsEnabled;
  final bool devModeAvailable;
  final GlobalKey<NavigatorState> navigatorKey;
  final GlobalKey<ScaffoldMessengerState>? messengerKey;
  final Widget child;
  final List<DevUserPreset>? initialPresets;
  final String? currentEmailOverride;
  final Future<void> Function(DevUserPreset preset)? onSelectPreset;
  final Future<void> Function()? onSignOut;

  const DevUserSwitcherOverlay({
    super.key,
    required this.enabled,
    this.simulateGpsEnabled = false,
    this.devModeAvailable = false,
    required this.navigatorKey,
    this.messengerKey,
    required this.child,
    this.initialPresets,
    this.currentEmailOverride,
    this.onSelectPreset,
    this.onSignOut,
  });

  static bool isDevModeAvailable(BuildContext context) {
    final overlay =
        context.findAncestorWidgetOfExactType<DevUserSwitcherOverlay>();
    return overlay?.devModeAvailable ?? false;
  }

  static bool isSimulateGpsEnabled(BuildContext context) {
    final overlay =
        context.findAncestorWidgetOfExactType<DevUserSwitcherOverlay>();
    return overlay?.simulateGpsEnabled ?? false;
  }

  @override
  State<DevUserSwitcherOverlay> createState() => _DevUserSwitcherOverlayState();
}

class _DevUserSwitcherOverlayState extends State<DevUserSwitcherOverlay> {
  List<DevUserPreset> _presets = defaultDevUserPresets;
  bool _presetsLoaded = false;
  bool _isExpanded = false;
  bool _isSwitching = false;
  String? _currentEmail;
  StreamSubscription<User?>? _authSub;

  @override
  void initState() {
    super.initState();
    _currentEmail = widget.currentEmailOverride;
    if (widget.initialPresets != null) {
      _presets = widget.initialPresets!;
      _presetsLoaded = true;
    } else if (widget.enabled) {
      _loadLocalPresets();
    }

    if (widget.enabled && widget.currentEmailOverride == null) {
      _bindAuthListener();
    }
  }

  @override
  void didUpdateWidget(covariant DevUserSwitcherOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !oldWidget.enabled) {
      if (!_presetsLoaded && widget.initialPresets == null) {
        _loadLocalPresets();
      }
      if (_authSub == null && widget.currentEmailOverride == null) {
        _bindAuthListener();
      }
    } else if (!widget.enabled && oldWidget.enabled) {
      _isExpanded = false;
      _authSub?.cancel();
      _authSub = null;
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  void _bindAuthListener() {
    try {
      _currentEmail = FirebaseAuth.instance.currentUser?.email;
      _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
        if (mounted) {
          setState(() => _currentEmail = user?.email);
        }
      });
    } catch (_) {
      // Allows widget tests to render without Firebase initialized.
    }
  }

  Future<void> _loadLocalPresets() async {
    _presetsLoaded = true;
    try {
      final raw = await rootBundle.loadString(kDevUsersAssetPath);
      final parsed = parseDevUserPresets(raw);
      if (mounted) {
        setState(() => _presets = parsed);
      }
    } catch (_) {
      // Teammate clones without dev_users.local.json fall back cleanly.
    }
  }

  void _showFeedback(String message) {
    final messenger = widget.messengerKey?.currentState ??
        ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  DevUserPreset? _matchedPreset() {
    final email = _currentEmail?.trim().toLowerCase() ?? '';
    if (email.isEmpty) return null;
    for (final preset in _presets) {
      if (preset.email.trim().toLowerCase() == email) {
        return preset;
      }
    }
    return null;
  }

  Future<void> _handleSelectPreset(DevUserPreset preset) async {
    setState(() {
      _isExpanded = false;
      _isSwitching = true;
    });

    try {
      if (widget.onSelectPreset != null) {
        await widget.onSelectPreset!(preset);
        return;
      }

      if (!preset.hasCredentials) {
        _showFeedback(
          'Add email & password for "${preset.label}" in $kDevUsersAssetPath.',
        );
        return;
      }

      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: preset.email.trim(),
        password: preset.password,
      );

      widget.navigatorKey.currentState?.pushNamedAndRemoveUntil(
        AppRoutes.auth,
        (route) => false,
      );
      _showFeedback('Switched to ${preset.label}');
    } catch (e) {
      _showFeedback('Dev switch failed: $e');
    } finally {
      if (mounted) {
        setState(() => _isSwitching = false);
      }
    }
  }

  Future<void> _handleSignOut() async {
    setState(() {
      _isExpanded = false;
      _isSwitching = true;
    });

    try {
      if (widget.onSignOut != null) {
        await widget.onSignOut!();
        return;
      }

      await FirebaseAuth.instance.signOut();
      widget.navigatorKey.currentState?.pushNamedAndRemoveUntil(
        AppRoutes.auth,
        (route) => false,
      );
      _showFeedback('Signed out (Dev Switcher)');
    } catch (e) {
      _showFeedback('Sign out failed: $e');
    } finally {
      if (mounted) {
        setState(() => _isSwitching = false);
      }
    }
  }

  IconData _iconForRole(String roleLabel) {
    final role = roleLabel.trim().toLowerCase();
    if (role == 'admin') return Icons.admin_panel_settings_outlined;
    if (role == 'police') return Icons.local_police_outlined;
    return Icons.person_outline;
  }

  Color _accentForRole(String roleLabel, ThemeData theme, XRempitStatusColors statusColors) {
    final role = roleLabel.trim().toLowerCase();
    if (role == 'admin') return theme.colorScheme.primary;
    if (role == 'police') return statusColors.solved;
    return theme.colorScheme.secondary;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return widget.child;
    }

    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final activePreset = _matchedPreset();
    final activeLabel = activePreset?.label ??
        ((_currentEmail?.trim().isNotEmpty ?? false) ? 'Signed In' : 'Guest');

    final topOffset = MediaQuery.paddingOf(context).top + kToolbarHeight + 8;

    return Stack(
      children: [
        widget.child,
        if (_isExpanded)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => setState(() => _isExpanded = false),
              child: const SizedBox.expand(),
            ),
          ),
        Positioned(
          top: topOffset,
          right: 12,
          child: SafeArea(
            top: false,
            left: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Material(
                  color: statusColors.chromeNavy.withValues(alpha: 0.94),
                  elevation: 4,
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: _isSwitching
                        ? null
                        : () => setState(() => _isExpanded = !_isExpanded),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: statusColors.radarAccent.withValues(alpha: 0.55),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: statusColors.radarAccent,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'DEV',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            activeLabel,
                            style: const TextStyle(
                              color: Color(0xFFF8FAFC),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 2),
                          if (_isSwitching)
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFFF8FAFC),
                              ),
                            )
                          else
                            Icon(
                              _isExpanded
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 18,
                              color: const Color(0xFFF8FAFC),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_isExpanded) ...[
                  const SizedBox(height: 6),
                  Material(
                    color: theme.colorScheme.surface,
                    elevation: 8,
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 224,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: statusColors.cardBorder),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                            child: Text(
                              'Quick Switch Account',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: statusColors.mutedText,
                              ),
                            ),
                          ),
                          const Divider(height: 1),
                          ..._presets.map((preset) {
                            final isCurrent = activePreset?.id == preset.id;
                            final accent = _accentForRole(
                              preset.roleLabel,
                              theme,
                              statusColors,
                            );
                            return InkWell(
                              onTap: () => _handleSelectPreset(preset),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      _iconForRole(preset.roleLabel),
                                      size: 18,
                                      color: accent,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            preset.label,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            preset.hasCredentials
                                                ? preset.roleLabel
                                                : '${preset.roleLabel} · No credentials',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: statusColors.mutedText,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isCurrent)
                                      Icon(
                                        Icons.check_circle,
                                        size: 16,
                                        color: accent,
                                      ),
                                  ],
                                ),
                              ),
                            );
                          }),
                          const Divider(height: 1),
                          InkWell(
                            borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(14),
                            ),
                            onTap: _handleSignOut,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.logout,
                                    size: 17,
                                    color: theme.colorScheme.primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    'Sign Out',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
