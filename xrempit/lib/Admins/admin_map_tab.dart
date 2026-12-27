import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../Components/hotspot_detail_sheet.dart';
import '../Components/map_tile_layer.dart';
import '../Components/report_image_preview.dart';
import '../Components/report_search_filter_bar.dart';
import '../Components/status_pill.dart';
import '../Models/police_station.dart';
import '../Pages/heatmap_screen.dart';
import '../Services/fetch_report_service.dart';
import '../Theme/app_theme.dart';

class AdminMapTab extends StatefulWidget {
  final List<AdminReportItem> reports;
  final void Function(AdminReportItem) onInspect;
  final Future<void> Function(GeoPoint) onOpenExternalMap;

  const AdminMapTab({
    super.key,
    required this.reports,
    required this.onInspect,
    required this.onOpenExternalMap,
  });

  @override
  State<AdminMapTab> createState() => _AdminMapTabState();
}

class _AdminMapTabState extends State<AdminMapTab> {
  static const List<String> _mapFilters = [
    'Active (<24h)',
    'All Active (incl. >24h)',
    '>24h Only',
    'In Progress',
    'Resolved',
    'All',
  ];

  String _selectedFilter = 'Active (<24h)';
  String? _selectedDocId;

  void _showPinPreview(AdminReportItem report) {
    final formattedTime =
        DateFormat('dd MMM yyyy · HH:mm').format(report.timestamp);
    final statusColors = XRempitStatusColors.of(context);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: HotspotDetailSheet.colorForType(report.type)
                          .withValues(alpha: 0.14),
                      foregroundColor:
                          HotspotDetailSheet.colorForType(report.type),
                      child: Icon(
                        HotspotDetailSheet.iconForType(report.type),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusColors.inputFill,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        report.reportId,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        report.type,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(status: report.status, type: report.type),
                  ],
                ),
                if (report.adminDisplayImageUrl.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ReportImagePreview(
                    url: report.adminDisplayImageUrl,
                    height: 150,
                  ),
                ],
                const SizedBox(height: 10),
                Text(
                  report.description.trim().isEmpty
                      ? 'No description provided'
                      : report.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Text(
                  '${report.location.trim().isEmpty ? 'GPS pin recorded' : report.location} · $formattedTime',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: statusColors.mutedText,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (report.geoPoint != null) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            widget.onOpenExternalMap(report.geoPoint!);
                          },
                          icon: const Icon(Icons.map_outlined, size: 18),
                          label: const Text('Google Maps'),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          widget.onInspect(report);
                        },
                        icon: const Icon(Icons.visibility_outlined, size: 18),
                        label: const Text('Inspect Case'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(() {
      if (mounted) {
        setState(() => _selectedDocId = null);
      }
    });
  }

  bool _hasSafeMapPoint(GeoPoint? point) =>
      point != null && isValidMapLatLng(point.latitude, point.longitude);

  Widget _buildLegendDot(Color color, String label, ThemeData theme) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    final visibleReports = widget.reports.where((item) {
      if (!_hasSafeMapPoint(item.geoPoint)) return false;
      return matchesAdminFilter(
        _selectedFilter,
        item.status,
        isOlderThan24h: item.isOlderThan24h(),
      );
    }).toList();

    return Column(
      children: [
        ReportSearchFilterBar(
          primaryFilters: _mapFilters.map((filter) {
            final count = widget.reports.where((item) {
              if (!_hasSafeMapPoint(item.geoPoint)) return false;
              return matchesAdminFilter(
                filter,
                item.status,
                isOlderThan24h: item.isOlderThan24h(),
              );
            }).length;
            return ReportFilterChipData(
              label: '$filter ($count)',
              selected: _selectedFilter == filter,
              onSelected: (_) {
                setState(() => _selectedFilter = filter);
              },
            );
          }).toList(),
        ),
        Expanded(
          child: Stack(
            children: [
              FlutterMap(
                options: MapOptions(
                  initialCenter: const LatLng(5.3542, 100.3008),
                  initialZoom: 14.5,
                  minZoom: 4.0,
                  maxZoom: 18.5,
                  cameraConstraint: CameraConstraint.containCenter(
                    bounds: LatLngBounds(
                      const LatLng(-80.0, -180.0),
                      const LatLng(80.0, 180.0),
                    ),
                  ),
                ),
                children: [
                  buildXRempitTileLayer(),
                  MarkerLayer(
                    markers: kPenangPoliceStations.map((station) {
                      return Marker(
                        width: 36,
                        height: 36,
                        point: station.coordinates,
                        child: PoliceStationMapMarker(
                          station: station,
                          onTap: () =>
                              showPoliceStationDetailSheet(context, station),
                        ),
                      );
                    }).toList(),
                  ),
                  MarkerLayer(
                    markers: visibleReports.map((report) {
                      final geoPoint = report.geoPoint!;
                      final isSelected = _selectedDocId == report.docId;
                      final pinColor =
                          HotspotDetailSheet.colorForType(report.type);

                      return Marker(
                        width: 40,
                        height: 40,
                        point: LatLng(geoPoint.latitude, geoPoint.longitude),
                        child: GestureDetector(
                          onTap: () {
                            setState(() => _selectedDocId = report.docId);
                            _showPinPreview(report);
                          },
                          child: TweenAnimationBuilder<double>(
                            tween: Tween<double>(
                              begin: 1.0,
                              end: isSelected ? 1.25 : 1.0,
                            ),
                            duration: const Duration(milliseconds: 200),
                            builder: (context, scale, _) {
                              return Transform.scale(
                                scale: scale,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: pinColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2.0,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color:
                                            pinColor.withValues(alpha: 0.45),
                                        blurRadius: 8,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    HotspotDetailSheet.iconForType(report.type),
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
              Positioned(
                bottom: 14,
                left: 12,
                right: 12,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Material(
                    elevation: 2,
                    borderRadius: BorderRadius.circular(14),
                    color: theme.colorScheme.surface.withValues(alpha: 0.94),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: statusColors.cardBorder),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        children: [
                          _buildLegendDot(
                            HotspotDetailSheet.colorForType('Illegal Racing'),
                            'Racing',
                            theme,
                          ),
                          _buildLegendDot(
                            HotspotDetailSheet.colorForType('Accident'),
                            'Accident',
                            theme,
                          ),
                          _buildLegendDot(
                            HotspotDetailSheet.colorForType('Gathering'),
                            'Gathering',
                            theme,
                          ),
                          _buildLegendDot(
                            HotspotDetailSheet.colorForType('Other'),
                            'Other',
                            theme,
                          ),
                          _buildLegendDot(
                            const Color(0xFF1E3A8A),
                            'Police Station',
                            theme,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
