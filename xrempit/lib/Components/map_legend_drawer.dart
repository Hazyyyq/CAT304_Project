import 'package:flutter/material.dart';

import '../Theme/app_theme.dart';

class MapLegendItem {
  final Color color;
  final String label;

  const MapLegendItem({
    required this.color,
    required this.label,
  });
}

class MapLegendDrawer extends StatefulWidget {
  final List<MapLegendItem> items;
  final bool initiallyExpanded;

  const MapLegendDrawer({
    super.key,
    required this.items,
    this.initiallyExpanded = true,
  });

  @override
  State<MapLegendDrawer> createState() => _MapLegendDrawerState();
}

class _MapLegendDrawerState extends State<MapLegendDrawer> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return Material(
      elevation: 2,
      borderRadius: BorderRadius.circular(14),
      color: theme.colorScheme.surface.withValues(alpha: 0.94),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: statusColors.cardBorder),
        ),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomLeft,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () => setState(() => _expanded = !_expanded),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.layers_outlined,
                        size: 14,
                        color: theme.colorScheme.onSurface,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Legend',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        _expanded
                            ? Icons.keyboard_arrow_down
                            : Icons.keyboard_arrow_up,
                        size: 16,
                        color: statusColors.mutedText,
                      ),
                    ],
                  ),
                ),
              ),
              if (_expanded) ...[
                Divider(
                  height: 1,
                  thickness: 1,
                  color: statusColors.cardBorder,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 5,
                    children: widget.items.map((item) {
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: item.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            item.label,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
