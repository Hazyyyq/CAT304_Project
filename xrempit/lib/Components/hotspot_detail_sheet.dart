// ignore_for_file: deprecated_member_use
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../Services/proximity_alert_service.dart';

class HotspotDetailSheet extends StatelessWidget {
  final String reportId;
  final String type;
  final String details;
  final String locationName;
  final String status;
  final LatLng coordinates;
  final double distanceKm;
  final Timestamp? timestamp;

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
    final Color themeColor = colorForType(type);
    final bool inZone =
        distanceKm <= ProximityAlertService.defaultAlertRadiusKm;
    final String formattedTime = timestamp != null
        ? DateFormat('dd MMM yyyy, hh:mm a').format(timestamp!.toDate())
        : 'Just now';

    return SafeArea(
      child: Padding(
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
                  color: Colors.grey.shade300,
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
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '#$reportId',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: inZone ? Colors.red.shade50 : Colors.blueGrey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color:
                      inZone ? Colors.red.shade200 : Colors.blueGrey.shade200,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    inZone ? Icons.warning_amber_rounded : Icons.near_me,
                    color: inZone ? Colors.red.shade700 : Colors.blueGrey,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      inZone
                          ? '${distanceKm.toStringAsFixed(2)} KM away • WITHIN 10 KM ALERT ZONE'
                          : '${distanceKm.toStringAsFixed(2)} KM away • Outside 10 KM zone',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: inZone
                            ? Colors.red.shade800
                            : Colors.blueGrey.shade800,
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
                const Icon(Icons.location_on_outlined,
                    size: 18, color: Colors.black54),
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
                const Icon(Icons.access_time, size: 18, color: Colors.black54),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$formattedTime • Status: $status',
                    style: const TextStyle(fontSize: 13, color: Colors.black54),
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
                  color: Colors.grey.shade100,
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
                      backgroundColor: Colors.black87,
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
