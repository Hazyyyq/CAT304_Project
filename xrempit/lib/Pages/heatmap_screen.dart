import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../Components/status_pill.dart';
import '../Models/police_case_status.dart';
import '../Police/police_triage_utils.dart';
import '../Services/firestore_service.dart';
import '../Theme/app_theme.dart';

bool shouldDisplayPublicMapPin(Map<String, dynamic> data, {DateTime? now}) {
  final rawGeo = data['GeoPoint'];
  final geoPoint = rawGeo is GeoPoint ? rawGeo : null;
  if (!hasValidGeoPoint(geoPoint)) return false;

  final rawTime = data['Time'];
  final DateTime? reportTime = rawTime is Timestamp
      ? rawTime.toDate()
      : (rawTime is DateTime ? rawTime : null);

  return isVisibleOnPublicMap(
    status: data['Status']?.toString(),
    reportTime: reportTime,
    now: now,
  );
}

class HeatmapScreen extends StatefulWidget {
  const HeatmapScreen({super.key});

  @override
  State<HeatmapScreen> createState() => _HeatmapScreenState();
}

class _HeatmapScreenState extends State<HeatmapScreen> {
  String? selectedReportId;
  late final Stream<QuerySnapshot> _reportsStream =
      firestoreDb.collection('reports').snapshots();

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);

    return Scaffold(
      body: StreamBuilder<QuerySnapshot>(
        stream: _reportsStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error loading map: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final reports = snapshot.data?.docs ?? [];

          return FlutterMap(
            options: const MapOptions(
              initialCenter: LatLng(5.3542, 100.3008),
              initialZoom: 15.5,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                subdomains: const ['a', 'b', 'c'],
              ),
              MarkerLayer(
                markers: reports
                    .map((doc) {
                      final data = doc.data() as Map<String, dynamic>? ?? {};
                      if (!shouldDisplayPublicMapPin(data)) return null;

                      final geoPoint = data['GeoPoint'] as GeoPoint;
                      final lastActionSummary =
                          data['lastActionSummary']?.toString().trim() ?? '';

                      final point = LatLng(
                        geoPoint.latitude,
                        geoPoint.longitude,
                      );
                      final isSelected = selectedReportId == doc.id;
                      final time = data['Time'] as Timestamp?;
                      final type = data['Type']?.toString() ?? 'Report';
                      final status = data['Status']?.toString() ?? 'Pending';
                      final pinColor = statusColors.colorForStatus(
                        status,
                        type: type,
                      );

                      return Marker(
                        width: 34,
                        height: 34,
                        point: point,
                        child: GestureDetector(
                          onTap: () async {
                            setState(() => selectedReportId = doc.id);

                            final formattedTime = time != null
                                ? DateFormat('dd MMM yyyy, HH:mm')
                                    .format(time.toDate())
                                : 'Unknown';

                            await showDialog(
                              context: context,
                              builder: (_) => AlertDialog(
                                title: Row(
                                  children: [
                                    Expanded(child: Text(type)),
                                    StatusPill(status: status, type: type),
                                  ],
                                ),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Details: ${data['Details']?.toString().trim().isNotEmpty == true ? data['Details'] : 'No description provided'}',
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Location: ${data['Location']?.toString().trim().isNotEmpty == true ? data['Location'] : 'GPS pin recorded'}',
                                    ),
                                    const SizedBox(height: 6),
                                    Text('Reported: $formattedTime'),
                                    if (lastActionSummary.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        'Police Update: $lastActionSummary',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Close'),
                                  ),
                                ],
                              ),
                            );

                            if (!mounted) return;
                            setState(() => selectedReportId = null);
                          },
                          child: TweenAnimationBuilder<double>(
                            tween: Tween<double>(
                              begin: 1.0,
                              end: isSelected ? 1.35 : 1.0,
                            ),
                            duration: const Duration(milliseconds: 220),
                            builder: (context, scale, child) {
                              return Transform.scale(
                                scale: scale,
                                child: Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: pinColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2.5,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black38,
                                        blurRadius: 6,
                                        offset: Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    type.toUpperCase() == 'SOS'
                                        ? Icons.priority_high
                                        : Icons.two_wheeler,
                                    size: 13,
                                    color: Colors.white,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      );
                    })
                    .whereType<Marker>()
                    .toList(),
              ),
            ],
          );
        },
      ),
    );
  }
}
