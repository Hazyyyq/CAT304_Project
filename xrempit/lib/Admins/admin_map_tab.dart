import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../Components/report_image_preview.dart';
import '../Components/status_pill.dart';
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
    'Solved',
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
                if (report.imageURL.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ReportImagePreview(
                    url: report.imageURL,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    final visibleReports = widget.reports.where((item) {
      if (item.geoPoint == null) return false;
      return matchesAdminFilter(
        _selectedFilter,
        item.status,
        isOlderThan24h: item.isOlderThan24h(),
      );
    }).toList();

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(
              bottom: BorderSide(color: statusColors.cardBorder),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _mapFilters.map((filter) {
                final count = widget.reports.where((item) {
                  if (item.geoPoint == null) return false;
                  return matchesAdminFilter(
                    filter,
                    item.status,
                    isOlderThan24h: item.isOlderThan24h(),
                  );
                }).length;
                final isSelected = _selectedFilter == filter;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('$filter ($count)'),
                    selected: isSelected,
                    selectedColor:
                        theme.colorScheme.secondary.withValues(alpha: 0.16),
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? theme.colorScheme.secondary
                          : theme.colorScheme.onSurface,
                    ),
                    side: BorderSide(
                      color: isSelected
                          ? theme.colorScheme.secondary
                          : statusColors.cardBorder,
                    ),
                    onSelected: (_) {
                      setState(() => _selectedFilter = filter);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        Expanded(
          child: FlutterMap(
            options: const MapOptions(
              initialCenter: LatLng(5.3542, 100.3008),
              initialZoom: 14.5,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                subdomains: const ['a', 'b', 'c'],
              ),
              MarkerLayer(
                markers: visibleReports.map((report) {
                  final geoPoint = report.geoPoint!;
                  final isSelected = _selectedDocId == report.docId;
                  final pinColor = statusColors.colorForStatus(
                    report.status,
                    type: report.type,
                  );

                  return Marker(
                    width: 34,
                    height: 34,
                    point: LatLng(geoPoint.latitude, geoPoint.longitude),
                    child: GestureDetector(
                      onTap: () {
                        setState(() => _selectedDocId = report.docId);
                        _showPinPreview(report);
                      },
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(
                          begin: 1.0,
                          end: isSelected ? 1.35 : 1.0,
                        ),
                        duration: const Duration(milliseconds: 200),
                        builder: (context, scale, _) {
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
                }).toList(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
