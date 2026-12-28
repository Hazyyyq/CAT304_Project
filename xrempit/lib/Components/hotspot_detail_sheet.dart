import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../Components/report_image_preview.dart';
import '../Components/status_pill.dart';
import '../Services/proximity_alert_service.dart';
import '../Theme/app_theme.dart';

class HotspotDetailSheet extends StatelessWidget {
  final String reportId;
  final String type;
  final String details;
  final String locationName;
  final String status;
  final LatLng coordinates;
  final double distanceKm;
  final Timestamp? timestamp;
  final String imageUrl;

  const HotspotDetailSheet({
    super.key,
    required this.reportId,
    required this.type,
    required this.details,
    required this.locationName,
    required this.status,
    required this.coordinates,
    required this.distanceKm,
    this.timestamp,
    this.imageUrl = '',
  });

  static Color colorForType(
    String type, {
    Brightness brightness = Brightness.light,
  }) {
    final isDark = brightness == Brightness.dark;
    switch (type.trim()) {
      case 'Illegal Racing':
        return isDark ? const Color(0xFFF87171) : const Color(0xFFC81E1E);
      case 'Accident':
        return isDark ? const Color(0xFFFB923C) : const Color(0xFFC2410C);
      case 'Gathering':
        return isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
      default:
        return isDark ? const Color(0xFF818CF8) : const Color(0xFF4338CA);
    }
  }

  static IconData iconForType(String type) {
    switch (type.trim()) {
      case 'Illegal Racing':
        return Icons.sports_motorsports;
      case 'Accident':
        return Icons.car_crash;
      case 'Gathering':
        return Icons.groups;
      default:
        return Icons.report_problem;
    }
  }

  static String severityLabelForType(String type) {
    switch (type.trim()) {
      case 'Illegal Racing':
        return 'HIGH-RISK HOTSPOT';
      case 'Accident':
        return 'ROAD HAZARD';
      case 'Gathering':
        return 'SUSPICIOUS GATHERING';
      default:
        return 'REPORTED INCIDENT';
    }
  }

  static Future<void> show({
    required BuildContext context,
    required String reportId,
    required String type,
    required String details,
    required String locationName,
    required String status,
    required LatLng coordinates,
    required double distanceKm,
    Timestamp? timestamp,
    String imageUrl = '',
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => HotspotDetailSheet(
        reportId: reportId,
        type: type,
        details: details,
        locationName: locationName,
        status: status,
        coordinates: coordinates,
        distanceKm: distanceKm,
        timestamp: timestamp,
        imageUrl: imageUrl,
      ),
    );
  }

  bool get _hasValidCoordinates =>
      coordinates.latitude.isFinite &&
      coordinates.longitude.isFinite &&
      (coordinates.latitude != 0 || coordinates.longitude != 0);

  Future<void> _openInGoogleMaps(BuildContext context) async {
    final Uri uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${coordinates.latitude},${coordinates.longitude}',
    );
    final bool launched =
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final Color themeColor = colorForType(type, brightness: theme.brightness);
    final bool inZone =
        distanceKm <= ProximityAlertService.defaultAlertRadiusKm;
    final String formattedTime = timestamp != null
        ? DateFormat('dd MMM yyyy, hh:mm a').format(timestamp!.toDate())
        : 'Just now';
    final zoneAccent =
        inZone ? theme.colorScheme.primary : statusColors.radarAccent;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: statusColors.cardBorder,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: themeColor.withValues(alpha: 0.14),
                  foregroundColor: themeColor,
                  radius: 22,
                  child: Icon(iconForType(type), size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        severityLabelForType(type),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: themeColor,
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            type,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (reportId.trim().isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: statusColors.inputFill,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                reportId.trim(),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(status: status, type: type),
              ],
            ),
            if (imageUrl.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              ReportImagePreview(url: imageUrl, height: 170),
            ],
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: zoneAccent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: zoneAccent.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    inZone ? Icons.warning_amber_rounded : Icons.near_me,
                    color: zoneAccent,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      inZone
                          ? '${distanceKm.toStringAsFixed(2)} KM away · WITHIN 10 KM ALERT ZONE'
                          : '${distanceKm.toStringAsFixed(2)} KM away · Outside 10 KM zone',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: zoneAccent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Builder(
              builder: (context) {
                final cleanLoc = locationName.trim();
                final displayLoc = (cleanLoc.isEmpty ||
                        cleanLoc.toLowerCase() == 'pinned hotspot')
                    ? 'N/A'
                    : cleanLoc;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 18,
                      color: statusColors.mutedText,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        displayLoc,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: displayLoc == 'N/A'
                              ? statusColors.mutedText
                              : null,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.access_time, size: 18, color: statusColors.mutedText),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    formattedTime,
                    style: TextStyle(
                      fontSize: 13,
                      color: statusColors.mutedText,
                    ),
                  ),
                ),
              ],
            ),
            if (details.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: statusColors.inputFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(details, style: const TextStyle(fontSize: 13.5)),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                if (_hasValidCoordinates) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _openInGoogleMaps(context),
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: const Text('Google Maps'),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
