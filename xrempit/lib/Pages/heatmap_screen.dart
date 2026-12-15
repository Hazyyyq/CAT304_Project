import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../Components/map_tile_layer.dart';
import '../Components/report_image_preview.dart';
import '../Components/status_pill.dart';
import '../Services/fetch_report_service.dart';
import '../Services/firestore_service.dart';
import '../Theme/app_theme.dart';

bool shouldDisplayPublicMapMarker(
  Map<String, dynamic> data, {
  DateTime? now,
}) {
  final status = data['Status']?.toString() ?? '';
  if (!isPublicMapVisibleStatus(status)) return false;
  final geo = data['GeoPoint'];
  if (geo is! GeoPoint) return false;
  if (geo.latitude == 0 && geo.longitude == 0) return false;
  final rawTime = data['Time'];
  if (rawTime is Timestamp) {
    return !isReportOlderThan24Hours(rawTime.toDate(), now: now);
  }
  return true;
}

class HeatmapScreen extends StatefulWidget {
  const HeatmapScreen({super.key});

  @override
  State<HeatmapScreen> createState() => _HeatmapScreenState();
}

class _HeatmapScreenState extends State<HeatmapScreen> {
  late final Stream<QuerySnapshot> _reportsStream;
  String? selectedReportId;

  @override
  void initState() {
    super.initState();
    _reportsStream = firestoreDb
        .collection('reports')
        .where('Status', whereIn: const ['Pending', 'In Progress'])
        .snapshots();
  }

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
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final reports = snapshot.data?.docs ?? [];

          return FlutterMap(
            options: const MapOptions(
              initialCenter: LatLng(5.3542, 100.3008),
              initialZoom: 15.5,
            ),
            children: [
              buildXRempitTileLayer(),
              MarkerLayer(
                markers: reports
                    .map((doc) {
                      final data = doc.data() as Map<String, dynamic>? ?? {};
                      if (!shouldDisplayPublicMapMarker(data)) return null;

                      final geoPoint = data['GeoPoint'] as GeoPoint;

                      final point = LatLng(
                        geoPoint.latitude,
                        geoPoint.longitude,
                      );
                      final isSelected = selectedReportId == doc.id;
                      final time = data['Time'] as Timestamp?;
                      final type = data['Type']?.toString() ?? 'Report';
                      final status = data['Status']?.toString() ?? 'Pending';
                      final imageUrl = extractReportImageUrl(data);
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
                                content: SizedBox(
                                  width: 320,
                                  child: SingleChildScrollView(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (imageUrl.isNotEmpty) ...[
                                          ReportImagePreview(
                                            url: imageUrl,
                                            height: 160,
                                          ),
                                          const SizedBox(height: 12),
                                        ],
                                        Text(
                                          'Details: ${data['Details']?.toString().trim().isNotEmpty == true ? data['Details'] : 'No description provided'}',
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Location: ${data['Location']?.toString().trim().isNotEmpty == true ? data['Location'] : 'GPS pin recorded'}',
                                        ),
                                        const SizedBox(height: 6),
                                        Text('Reported: $formattedTime'),
                                      ],
                                    ),
                                  ),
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
                                  child: const Icon(
                                    Icons.two_wheeler,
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
