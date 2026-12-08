// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../Services/proximity_alert_service.dart';
import 'hotspot_detail_sheet.dart';

class ProximityAlertDialog extends StatelessWidget {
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
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ProximityAlertDialog(
        newlyEnteredHotspots: newlyEnteredHotspots,
        onLocateNearest: onLocateNearest,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final NearbyHotspot closest = newlyEnteredHotspots.first;
    final int extraCount = newlyEnteredHotspots.length - 1;
    final Color accentColor = HotspotDetailSheet.colorForType(closest.type);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titlePadding: EdgeInsets.zero,
      title: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.red.shade800,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.white, size: 26),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'PROXIMITY SAFETY ALERT',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Active hotspot detected within your 10 KM driving radius. Drive cautiously or consider an alternative route.',
            style: TextStyle(fontSize: 13, color: Colors.black87),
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
                  style: const TextStyle(fontSize: 12.5, color: Colors.black87),
                ),
                if (closest.details.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Note: ${closest.details}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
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
                color: Colors.red.shade700,
              ),
            ),
          ],
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            onLocateNearest();
          },
          child: const Text('Locate on Map'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red.shade800,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(context),
          child: const Text('Acknowledge'),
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

    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(20),
      color: hasDanger ? Colors.red.shade700 : Colors.green.shade700,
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
                      ? '${nearbyHotspots.length} Alert(s) in 10 KM • ${closest!.distanceKm.toStringAsFixed(1)} KM'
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
