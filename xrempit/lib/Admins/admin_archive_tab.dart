import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Components/report_search_filter_bar.dart';
import '../Components/status_pill.dart';
import '../Services/fetch_report_service.dart';
import '../Theme/app_theme.dart';

class AdminArchiveTab extends StatefulWidget {
  final List<AdminReportItem> reports;
  final void Function(AdminReportItem) onInspect;

  const AdminArchiveTab({
    super.key,
    required this.reports,
    required this.onInspect,
  });

  @override
  State<AdminArchiveTab> createState() => _AdminArchiveTabState();
}

class _AdminArchiveTabState extends State<AdminArchiveTab> {
  static const List<String> _statusFilters = [
    'All',
    'Resolved',
    'Unresolved',
    'In Progress',
    'Pending',
    '>24h',
  ];

  static const List<String> _categoryFilters = [
    'All',
    'Illegal Racing',
    'Gathering',
    'Accident',
    'Other',
  ];

  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String _selectedStatus = 'All';
  String _selectedCategory = 'All';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);

    final filtered = widget.reports.where((item) {
      if (!matchesArchiveSearch(item, _query)) return false;
      if (!matchesAdminFilter(
        _selectedStatus,
        item.status,
        isOlderThan24h: item.isOlderThan24h(),
      )) {
        return false;
      }
      if (!matchesCategoryFilter(_selectedCategory, item.type)) return false;
      return true;
    }).toList();

    filtered.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    return Column(
      children: [
        ReportSearchFilterBar(
          searchController: _searchCtrl,
          searchQuery: _query,
          onSearchChanged: (val) => setState(() => _query = val),
          onClearSearch: () {
            _searchCtrl.clear();
            setState(() => _query = '');
          },
          primaryFilters: _statusFilters.map((status) {
            final count = widget.reports
                .where(
                  (item) =>
                      matchesAdminFilter(
                        status,
                        item.status,
                        isOlderThan24h: item.isOlderThan24h(),
                      ) &&
                      matchesCategoryFilter(_selectedCategory, item.type),
                )
                .length;
            return ReportFilterChipData(
              label: '$status ($count)',
              selected: _selectedStatus == status,
              onSelected: (_) => setState(() => _selectedStatus = status),
            );
          }).toList(),
          secondaryFilters: _categoryFilters.map((category) {
            return ReportFilterChipData(
              label: category,
              selected: _selectedCategory == category,
              usePrimaryAccent: true,
              onSelected: (_) => setState(() => _selectedCategory = category),
            );
          }).toList(),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.folder_open_outlined,
                          size: 46,
                          color: statusColors.mutedText,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _query.trim().isNotEmpty
                              ? 'No reports match "${_query.trim()}"'
                              : 'No matching archive records',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    final formattedTime =
                        DateFormat('dd MMM yyyy · HH:mm').format(item.timestamp);
                    final expired24h = item.isOlderThan24h();

                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 7,
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => widget.onInspect(item),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: statusColors.inputFill,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            item.reportId,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          item.type,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (expired24h)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: statusColors.mutedText
                                                  .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              '>24h',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: statusColors.mutedText,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  StatusPill(
                                    status: item.status,
                                    type: item.type,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                item.location.trim().isEmpty
                                    ? 'GPS pin recorded'
                                    : item.location,
                                style: const TextStyle(fontSize: 14),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                item.userId.isEmpty
                                    ? '${item.username} · $formattedTime'
                                    : '${item.username} (${item.userId}) · $formattedTime',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: statusColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
