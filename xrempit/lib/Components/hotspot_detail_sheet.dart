// ignore_for_file: deprecated_member_use
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../Services/proximity_alert_service.dart';
import '../Theme/app_theme.dart';
import 'report_image_preview.dart';
import 'status_pill.dart';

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

  static Color colorForType(String type) {
    switch (type.trim()) {
      case 'SOS':
        return Colors.red.shade900;
      case 'Illegal Racing':
        return Colors.redAccent.shade700;
      case 'Accident':
        return Colors.deepOrange.shade700;
      case 'Gathering':
        return Colors.amber.shade800;
      default:
        return Colors.indigo.shade600;
    }
  }

  static IconData iconForType(String type) {
    switch (type.trim()) {
      case 'SOS':
        return Icons.sos;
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
      case 'SOS':
        return 'CRITICAL EMERGENCY';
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
    final Color themeColor = colorForType(type);
    final bool inZone =
        distanceKm <= ProximityAlertService.defaultAlertRadiusKm;
    final String formattedTime = timestamp != null
        ? DateFormat('dd MMM yyyy, hh:mm a').format(timestamp!.toDate())
        : 'Just now';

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
                      Text(
                        type,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusPill(status: status, type: type),
              ],
            ),
            if (imageUrl.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              ReportImagePreview(
                url: imageUrl,
                height: 150,
              ),
            ],
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: (inZone ? theme.colorScheme.primary : statusColors.inProgress)
                    .withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color:
                      (inZone ? theme.colorScheme.primary : statusColors.inProgress)
                          .withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    inZone ? Icons.warning_amber_rounded : Icons.near_me,
                    color:
                        inZone ? theme.colorScheme.primary : statusColors.inProgress,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      inZone
                          ? '${distanceKm.toStringAsFixed(2)} KM away | WITHIN 10 KM ALERT ZONE'
                          : '${distanceKm.toStringAsFixed(2)} KM away | Outside 10 KM zone',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: inZone
                            ? theme.colorScheme.primary
                            : statusColors.inProgress,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.location_on_outlined,
                    size: 18, color: statusColors.mutedText),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$locationName (${coordinates.latitude.toStringAsFixed(4)}, ${coordinates.longitude.toStringAsFixed(4)})',
                    style: const TextStyle(fontSize: 13.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.access_time, size: 18, color: statusColors.mutedText),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '#$reportId · $formattedTime',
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
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openInGoogleMaps(context),
                    icon: const Icon(Icons.map_outlined, size: 18),
                    label: const Text('Google Maps'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: statusColors.chromeNavy,
                      foregroundColor: Colors.white,
                    ),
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
