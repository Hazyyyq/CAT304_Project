import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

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
    final theme = Theme.of(context);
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
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(
              bottom: BorderSide(color: statusColors.cardBorder),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _searchCtrl,
                onChanged: (val) => setState(() => _query = val),
                decoration: InputDecoration(
                  hintText: 'Search ID, reporter, location...',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close, size: 18),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _statusFilters.map((status) {
                    final selected = _selectedStatus == status;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(status),
                        selected: selected,
                        selectedColor: theme.colorScheme.secondary
                            .withValues(alpha: 0.16),
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? theme.colorScheme.secondary
                              : theme.colorScheme.onSurface,
                        ),
                        side: BorderSide(
                          color: selected
                              ? theme.colorScheme.secondary
                              : statusColors.cardBorder,
                        ),
                        onSelected: (_) {
                          setState(() => _selectedStatus = status);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _categoryFilters.map((category) {
                    final selected = _selectedCategory == category;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(category),
                        selected: selected,
                        selectedColor:
                            theme.colorScheme.primary.withValues(alpha: 0.14),
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurface,
                        ),
                        side: BorderSide(
                          color: selected
                              ? theme.colorScheme.primary
                              : statusColors.cardBorder,
                        ),
                        onSelected: (_) {
                          setState(() => _selectedCategory = category);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.folder_open_outlined,
                        size: 46,
                        color: statusColors.mutedText,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'No matching archive records',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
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
                        vertical: 6,
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => widget.onInspect(item),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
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
                                            fontSize: 15.5,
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
