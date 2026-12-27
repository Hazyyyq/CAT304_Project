import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../Components/hotspot_detail_sheet.dart';
import '../Components/map_legend_drawer.dart';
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
    'Current Active',
    'Pending',
    'In Progress',
    'Unresolved',
    'All',
  ];

  String _selectedFilter = 'Current Active';
  String? _selectedDocId;

  void _showPinPreview(AdminReportItem report) {
    final formattedTime =
        DateFormat('dd MMM yyyy, hh:mm a').format(report.timestamp);
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final themeColor = HotspotDetailSheet.colorForType(
      report.type,
      brightness: theme.brightness,
    );
    final cleanLocation = report.location.trim();
    final displayLocation = cleanLocation.isEmpty ? 'N/A' : cleanLocation;
    final cleanDescription = report.description.trim();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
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
                      radius: 22,
                      backgroundColor: themeColor.withValues(alpha: 0.14),
                      foregroundColor: themeColor,
                      child: Icon(
                        HotspotDetailSheet.iconForType(report.type),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            HotspotDetailSheet.severityLabelForType(
                              report.type,
                            ),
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
                                report.type,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (report.reportId.trim().isNotEmpty)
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
                                    report.reportId.trim(),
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
                    StatusPill(status: report.status, type: report.type),
                  ],
                ),
                if (report.adminDisplayImageUrl.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ReportImagePreview(
                    url: report.adminDisplayImageUrl,
                    height: 170,
                  ),
                ],
                const SizedBox(height: 12),
                Row(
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
                        displayLocation,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: displayLocation == 'N/A'
                              ? statusColors.mutedText
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      Icons.access_time,
                      size: 18,
                      color: statusColors.mutedText,
                    ),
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
                if (cleanDescription.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: statusColors.inputFill,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      cleanDescription,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (_hasSafeMapPoint(report.geoPoint)) ...[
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

  Color? _mapFilterAccent(String filter, XRempitStatusColors statusColors) {
    switch (filter) {
      case 'Pending':
        return statusColors.pending;
      case 'In Progress':
        return statusColors.inProgress;
      case 'Unresolved':
        return statusColors.unresolved;
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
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
              accentColor: _mapFilterAccent(filter, statusColors),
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
                  minZoom: kXRempitMinZoom,
                  maxZoom: kXRempitMaxZoom,
                  cameraConstraint: CameraConstraint.containCenter(
                    bounds: kMalaysiaMapBounds,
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
                          child: Transform.scale(
                            scale: isSelected ? 1.2 : 1.0,
                            child: Container(
                              decoration: BoxDecoration(
                                color: pinColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2.0,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 4,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Icon(
                                HotspotDetailSheet.iconForType(report.type),
                                size: 18,
                                color: Colors.white,
                              ),
                            ),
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
                  child: MapLegendDrawer(
                    items: [
                      MapLegendItem(
                        color:
                            HotspotDetailSheet.colorForType('Illegal Racing'),
                        label: 'Racing',
                      ),
                      MapLegendItem(
                        color: HotspotDetailSheet.colorForType('Accident'),
                        label: 'Accident',
                      ),
                      MapLegendItem(
                        color: HotspotDetailSheet.colorForType('Gathering'),
                        label: 'Gathering',
                      ),
                      MapLegendItem(
                        color: HotspotDetailSheet.colorForType('Other'),
                        label: 'Other',
                      ),
                      const MapLegendItem(
                        color: Color(0xFF1E3A8A),
                        label: 'Police Station',
                      ),
                    ],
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
