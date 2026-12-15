import 'package:flutter/material.dart';

import '../Theme/app_theme.dart';

class ReportFilterChipData {
  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;
  final bool usePrimaryAccent;

  const ReportFilterChipData({
    required this.label,
    required this.selected,
    required this.onSelected,
    this.usePrimaryAccent = false,
  });
}

class ReportSearchFilterBar extends StatelessWidget {
  final TextEditingController? searchController;
  final String searchQuery;
  final ValueChanged<String>? onSearchChanged;
  final VoidCallback? onClearSearch;
  final String searchHint;
  final List<ReportFilterChipData> primaryFilters;
  final List<ReportFilterChipData> secondaryFilters;

  const ReportSearchFilterBar({
    super.key,
    this.searchController,
    this.searchQuery = '',
    this.onSearchChanged,
    this.onClearSearch,
    this.searchHint = 'Search ID, location, details, or user...',
    this.primaryFilters = const [],
    this.secondaryFilters = const [],
  });

  Widget _buildChipStrip(
    ThemeData theme,
    XRempitStatusColors statusColors,
    List<ReportFilterChipData> filters,
  ) {
    return Center(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: filters.map((item) {
            final accent = item.usePrimaryAccent
                ? theme.colorScheme.primary
                : theme.colorScheme.secondary;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(item.label),
                selected: item.selected,
                selectedColor:
                    accent.withValues(alpha: item.usePrimaryAccent ? 0.14 : 0.16),
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: item.selected ? accent : theme.colorScheme.onSurface,
                ),
                side: BorderSide(
                  color: item.selected ? accent : statusColors.cardBorder,
                ),
                onSelected: item.onSelected,
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: statusColors.cardBorder),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (searchController != null) ...[
                TextField(
                  controller: searchController,
                  onChanged: onSearchChanged,
                  decoration: InputDecoration(
                    hintText: searchHint,
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: searchQuery.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            tooltip: 'Clear search',
                            onPressed: onClearSearch,
                          ),
                    isDense: true,
                  ),
                ),
                if (primaryFilters.isNotEmpty) const SizedBox(height: 10),
              ],
              if (primaryFilters.isNotEmpty)
                _buildChipStrip(theme, statusColors, primaryFilters),
              if (secondaryFilters.isNotEmpty) ...[
                const SizedBox(height: 8),
                _buildChipStrip(theme, statusColors, secondaryFilters),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
