import 'dart:async';
import 'package:flutter/material.dart';

import '../Services/alert_sound_native.dart'
    if (dart.library.js_interop) '../Services/alert_sound_web.dart';
import '../Services/proximity_alert_service.dart';
import '../Theme/app_theme.dart';
import 'hotspot_detail_sheet.dart';

class ProximityAlertDialog extends StatefulWidget {
  final List<NearbyHotspot> newlyEnteredHotspots;
  final VoidCallback onLocateNearest;

  const ProximityAlertDialog({
    super.key,
    required this.newlyEnteredHotspots,
    required this.onLocateNearest,
  });

  static Future<void> show({
    required BuildContext context,
    required List<NearbyHotspot> newlyEnteredHotspots,
    required VoidCallback onLocateNearest,
  }) {
    if (newlyEnteredHotspots.isEmpty) {
      return Future<void>.value();
    }
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      useRootNavigator: true,
      builder: (_) => ProximityAlertDialog(
        newlyEnteredHotspots: newlyEnteredHotspots,
        onLocateNearest: onLocateNearest,
      ),
    );
  }

  @override
  State<ProximityAlertDialog> createState() => _ProximityAlertDialogState();
}

class _ProximityAlertDialogState extends State<ProximityAlertDialog> {
  static const int _autoDismissSeconds = 3;

  Timer? _countdownTimer;
  int _secondsRemaining = _autoDismissSeconds;
  bool _didTriggerAction = false;
  bool _isClosing = false;

  @override
  void initState() {
    super.initState();
    playShortProximityAlarm();

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        _closeDialog();
      } else {
        setState(() {
          _secondsRemaining--;
        });
      }
    });
  }

  void _closeDialog({VoidCallback? afterClose}) {
    _countdownTimer?.cancel();
    if (!mounted || _isClosing) return;
    _isClosing = true;
    if (afterClose != null && !_didTriggerAction) {
      _didTriggerAction = true;
      afterClose();
    }
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      if (route.isCurrent) {
        navigator.pop();
      } else {
        navigator.removeRoute(route);
      }
    } else if (navigator.canPop()) {
      navigator.pop();
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.newlyEnteredHotspots.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final statusColors = XRempitStatusColors.of(context);
    final NearbyHotspot closest = widget.newlyEnteredHotspots.first;
    final int extraCount = widget.newlyEnteredHotspots.length - 1;
    final Color accentColor = HotspotDetailSheet.colorForType(
      closest.type,
      brightness: theme.brightness,
    );
    final Color headerColor =
        isDark ? const Color(0xFFB91C1C) : theme.colorScheme.primary;

    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: statusColors.cardBorder),
      ),
      titlePadding: EdgeInsets.zero,
      title: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: headerColor,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(17)),
            ),
            child: Row(
              children: [
                const Icon(Icons.volume_up_rounded,
                    color: Colors.white, size: 22),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'PROXIMITY SAFETY ALERT',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${_secondsRemaining}s',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          LinearProgressIndicator(
            value: _secondsRemaining / _autoDismissSeconds,
            minHeight: 4,
            backgroundColor: headerColor.withValues(alpha: isDark ? 0.28 : 0.16),
            valueColor: AlwaysStoppedAnimation<Color>(statusColors.pending),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Active hotspot within your 10 KM radius. Auto-closing in $_secondsRemaining second(s) for hands-free driving safety.',
              style: TextStyle(
                fontSize: 13,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accentColor.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(HotspotDetailSheet.iconForType(closest.type),
                          color: accentColor, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${closest.type} (#${closest.reportId})',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14.5,
                            color: accentColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Distance: ${closest.distanceKm.toStringAsFixed(2)} KM away',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13.5),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Location: ${closest.locationName}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  if (closest.details.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Note: ${closest.details}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: statusColors.mutedText,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (extraCount > 0) ...[
              const SizedBox(height: 10),
              Text(
                '+ $extraCount additional active hotspot(s) within 10 KM.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      actions: [
        TextButton(
          onPressed: () =>
              _closeDialog(afterClose: widget.onLocateNearest),
          child: const Text('Locate on Map'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: headerColor,
            foregroundColor: Colors.white,
          ),
          onPressed: _closeDialog,
          child: Text('Acknowledge (${_secondsRemaining}s)'),
        ),
      ],
    );
  }
}

class ProximityStatusBanner extends StatelessWidget {
  final List<NearbyHotspot> nearbyHotspots;
  final VoidCallback? onTapNearest;

  const ProximityStatusBanner({
    super.key,
    required this.nearbyHotspots,
    this.onTapNearest,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasDanger = nearbyHotspots.isNotEmpty;
    final NearbyHotspot? closest = hasDanger ? nearbyHotspots.first : null;
    final Color bannerColor =
        hasDanger ? const Color(0xFFC81E1E) : const Color(0xFF047857);

    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(20),
      color: bannerColor,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: hasDanger ? onTapNearest : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                hasDanger
                    ? Icons.notifications_active
                    : Icons.verified_user_outlined,
                color: Colors.white,
                size: 16,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  hasDanger
                      ? '${nearbyHotspots.length} Alert(s) in 10 KM | ${closest!.distanceKm.toStringAsFixed(1)} KM'
                      : 'Safe Zone: 0 Hotspots in 10 KM',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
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
