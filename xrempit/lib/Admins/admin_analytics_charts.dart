import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../Theme/app_theme.dart';
import 'admin_analytics_utils.dart';

class _StatusSlice {
  final String status;
  final int count;
  final Color color;

  const _StatusSlice({
    required this.status,
    required this.count,
    required this.color,
  });
}

class StatusDistributionChart extends StatefulWidget {
  final int pending;
  final int inProgress;
  final int resolved;
  final int unresolved;
  final String? selectedStatus;
  final ValueChanged<String?> onSelectStatus;

  const StatusDistributionChart({
    super.key,
    required this.pending,
    required this.inProgress,
    required this.resolved,
    required this.unresolved,
    required this.selectedStatus,
    required this.onSelectStatus,
  });

  @override
  State<StatusDistributionChart> createState() =>
      _StatusDistributionChartState();
}

class _StatusDistributionChartState extends State<StatusDistributionChart> {
  String? _hoveredStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final total =
        widget.pending + widget.inProgress + widget.resolved + widget.unresolved;

    final slices = <_StatusSlice>[
      _StatusSlice(
        status: 'Pending',
        count: widget.pending,
        color: statusColors.pending,
      ),
      _StatusSlice(
        status: 'In Progress',
        count: widget.inProgress,
        color: statusColors.inProgress,
      ),
      _StatusSlice(
        status: 'Resolved',
        count: widget.resolved,
        color: statusColors.solved,
      ),
      _StatusSlice(
        status: 'Unresolved',
        count: widget.unresolved,
        color: statusColors.unresolved,
      ),
    ];

    final activeStatus = _hoveredStatus ?? widget.selectedStatus;
    _StatusSlice? focusedSlice;
    if (activeStatus != null) {
      for (final s in slices) {
        if (s.status == activeStatus) {
          focusedSlice = s;
          break;
        }
      }
    }

    final centerValue =
        focusedSlice != null ? '${focusedSlice.count}' : '$total';
    final centerSubtitle = focusedSlice != null
        ? (total == 0
            ? focusedSlice.status
            : '${focusedSlice.status} (${(focusedSlice.count * 100 / total).toStringAsFixed(0)}%)')
        : (total == 1 ? 'Total Case' : 'Total Cases');

    final donut = SizedBox(
      width: 152,
      height: 152,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(152, 152),
            painter: _DonutChartPainter(
              slices: slices,
              total: total,
              highlightedStatus: activeStatus,
              emptyRingColor: statusColors.cardBorder,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  centerValue,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: focusedSlice?.color ?? theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  centerSubtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: statusColors.mutedText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final legend = Column(
      mainAxisSize: MainAxisSize.min,
      children: slices.map((slice) {
        final pct = total == 0 ? 0.0 : (slice.count / total) * 100.0;
        final isSelected = widget.selectedStatus == slice.status;
        final isHovered = _hoveredStatus == slice.status;
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: MouseRegion(
            onEnter: (_) => setState(() => _hoveredStatus = slice.status),
            onExit: (_) {
              if (_hoveredStatus == slice.status) {
                setState(() => _hoveredStatus = null);
              }
            },
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => widget.onSelectStatus(
                isSelected ? null : slice.status,
              ),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: isSelected
                      ? slice.color.withValues(alpha: 0.14)
                      : (isHovered
                          ? statusColors.inputFill
                          : Colors.transparent),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected
                        ? slice.color.withValues(alpha: 0.55)
                        : statusColors.cardBorder.withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: slice.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        slice.status,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${slice.count}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 44,
                      child: Text(
                        '${pct.toStringAsFixed(0)}%',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 12,
                          color: statusColors.mutedText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 360) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              donut,
              const SizedBox(width: 18),
              Expanded(child: legend),
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            donut,
            const SizedBox(height: 14),
            legend,
          ],
        );
      },
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  final List<_StatusSlice> slices;
  final int total;
  final String? highlightedStatus;
  final Color emptyRingColor;

  const _DonutChartPainter({
    required this.slices,
    required this.total,
    required this.highlightedStatus,
    required this.emptyRingColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final strokeWidth = 22.0;
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2 - 4;
    final rect = Rect.fromCircle(center: center, radius: radius);

    if (total <= 0) {
      final paint = Paint()
        ..color = emptyRingColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;
      canvas.drawCircle(center, radius, paint);
      return;
    }

    final nonZeroCount = slices.where((s) => s.count > 0).length;
    final gapRad = nonZeroCount > 1 ? 0.035 : 0.0;
    double startAngle = -math.pi / 2;

    for (final slice in slices) {
      if (slice.count <= 0) continue;
      final fullSweep = (slice.count / total) * (2 * math.pi);
      final sweep = math.max(0.02, fullSweep - gapRad);
      final isHighlighted = highlightedStatus == slice.status;
      final dimmed = highlightedStatus != null && !isHighlighted;

      final paint = Paint()
        ..color = dimmed ? slice.color.withValues(alpha: 0.32) : slice.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = isHighlighted ? strokeWidth + 3.5 : strokeWidth
        ..strokeCap = StrokeCap.butt;

      canvas.drawArc(rect, startAngle + gapRad / 2, sweep, false, paint);
      startAngle += fullSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) {
    return oldDelegate.total != total ||
        oldDelegate.highlightedStatus != highlightedStatus ||
        oldDelegate.emptyRingColor != emptyRingColor ||
        oldDelegate.slices != slices;
  }
}

class CaseVolumeTrendChart extends StatefulWidget {
  final List<AnalyticsTrendBucket> buckets;
  final AnalyticsTrendGranularity granularity;

  const CaseVolumeTrendChart({
    super.key,
    required this.buckets,
    required this.granularity,
  });

  @override
  State<CaseVolumeTrendChart> createState() => _CaseVolumeTrendChartState();
}

class _CaseVolumeTrendChartState extends State<CaseVolumeTrendChart> {
  int? _activeIndex;

  String get _granularityLabel {
    switch (widget.granularity) {
      case AnalyticsTrendGranularity.hourly:
        return '4-Hour Blocks';
      case AnalyticsTrendGranularity.daily:
        return 'Daily';
      case AnalyticsTrendGranularity.weekly:
        return 'Weekly';
      case AnalyticsTrendGranularity.monthly:
        return 'Monthly';
    }
  }

  @override
  void didUpdateWidget(covariant CaseVolumeTrendChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_activeIndex != null && _activeIndex! >= widget.buckets.length) {
      _activeIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final incomingColor = theme.colorScheme.secondary;
    final resolvedColor = statusColors.solved;
    final unresolvedColor = statusColors.unresolved;

    int maxVal = 0;
    int totalEvents = 0;
    for (final b in widget.buckets) {
      if (b.incoming > maxVal) maxVal = b.incoming;
      if (b.resolved > maxVal) maxVal = b.resolved;
      if (b.unresolved > maxVal) maxVal = b.unresolved;
      totalEvents += b.incoming + b.resolved + b.unresolved;
    }

    if (widget.buckets.isEmpty || totalEvents == 0) {
      return SizedBox(
        height: 184,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.bar_chart_outlined,
                size: 36,
                color: statusColors.mutedText,
              ),
              const SizedBox(height: 8),
              Text(
                'No dated cases in this timeline',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: statusColors.mutedText,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final yMax = maxVal < 2 ? 2 : maxVal;
    final yMid = (yMax / 2).round();
    final selectedBucket =
        (_activeIndex != null && _activeIndex! < widget.buckets.length)
            ? widget.buckets[_activeIndex!]
            : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _TrendLegendDot(color: incomingColor, label: 'Incoming'),
            _TrendLegendDot(color: resolvedColor, label: 'Resolved'),
            _TrendLegendDot(color: unresolvedColor, label: 'Unresolved'),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: statusColors.inputFill,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                _granularityLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: statusColors.mutedText,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: statusColors.inputFill,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            selectedBucket != null
                ? '${selectedBucket.tooltipLabel}  ·  Incoming: ${selectedBucket.incoming}  ·  Resolved: ${selectedBucket.resolved}  ·  Unresolved: ${selectedBucket.unresolved}'
                : 'Tap or hover a bar for exact counts',
            style: TextStyle(
              fontSize: 12,
              fontWeight:
                  selectedBucket != null ? FontWeight.w600 : FontWeight.w500,
              color: selectedBucket != null
                  ? theme.colorScheme.onSurface
                  : statusColors.mutedText,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final count = widget.buckets.length;
            final labelStep = count > 8 && constraints.maxWidth < 460
                ? 2
                : (count > 10 && constraints.maxWidth < 600 ? 2 : 1);

            return SizedBox(
              height: 156,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 26,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 22),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '$yMax',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: statusColors.mutedText,
                            ),
                          ),
                          Text(
                            '$yMid',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: statusColors.mutedText,
                            ),
                          ),
                          Text(
                            '0',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: statusColors.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          bottom: 22,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Divider(
                                height: 1,
                                color: statusColors.cardBorder
                                    .withValues(alpha: 0.7),
                              ),
                              Divider(
                                height: 1,
                                color: statusColors.cardBorder
                                    .withValues(alpha: 0.45),
                              ),
                              Divider(
                                height: 1,
                                color: statusColors.cardBorder,
                              ),
                            ],
                          ),
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: List.generate(count, (i) {
                            final bucket = widget.buckets[i];
                            final isSelected = _activeIndex == i;
                            final showLabel =
                                i % labelStep == 0 || i == count - 1;
                            final incomingFrac =
                                (bucket.incoming / yMax).clamp(0.0, 1.0);
                            final resolvedFrac =
                                (bucket.resolved / yMax).clamp(0.0, 1.0);
                            final unresolvedFrac =
                                (bucket.unresolved / yMax).clamp(0.0, 1.0);

                            return Expanded(
                              child: MouseRegion(
                                onEnter: (_) =>
                                    setState(() => _activeIndex = i),
                                onExit: (_) {
                                  if (_activeIndex == i) {
                                    setState(() => _activeIndex = null);
                                  }
                                },
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => setState(() {
                                    _activeIndex = isSelected ? null : i;
                                  }),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? incomingColor.withValues(
                                              alpha: 0.08,
                                            )
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 1.5,
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        Expanded(
                                          child: LayoutBuilder(
                                            builder: (_, barBox) {
                                              final maxH = math.max(
                                                0.0,
                                                barBox.maxHeight - 4,
                                              );
                                              final incH = bucket.incoming == 0
                                                  ? 0.0
                                                  : math.max(
                                                      4.0,
                                                      maxH * incomingFrac,
                                                    );
                                              final resH = bucket.resolved == 0
                                                  ? 0.0
                                                  : math.max(
                                                      4.0,
                                                      maxH * resolvedFrac,
                                                    );
                                              final unresH =
                                                  bucket.unresolved == 0
                                                      ? 0.0
                                                      : math.max(
                                                          4.0,
                                                          maxH * unresolvedFrac,
                                                        );
                                              final barW = math.min(
                                                9.5,
                                                math.max(
                                                  3.5,
                                                  (barBox.maxWidth - 6) / 3,
                                                ),
                                              );
                                              return Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.end,
                                                children: [
                                                  Container(
                                                    width: barW,
                                                    height: incH,
                                                    decoration: BoxDecoration(
                                                      color: incomingColor
                                                          .withValues(
                                                        alpha: isSelected
                                                            ? 1.0
                                                            : 0.85,
                                                      ),
                                                      borderRadius:
                                                          const BorderRadius
                                                              .vertical(
                                                        top:
                                                            Radius.circular(3),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 1.5),
                                                  Container(
                                                    width: barW,
                                                    height: resH,
                                                    decoration: BoxDecoration(
                                                      color: resolvedColor
                                                          .withValues(
                                                        alpha: isSelected
                                                            ? 1.0
                                                            : 0.85,
                                                      ),
                                                      borderRadius:
                                                          const BorderRadius
                                                              .vertical(
                                                        top:
                                                            Radius.circular(3),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 1.5),
                                                  Container(
                                                    width: barW,
                                                    height: unresH,
                                                    decoration: BoxDecoration(
                                                      color: unresolvedColor
                                                          .withValues(
                                                        alpha: isSelected
                                                            ? 1.0
                                                            : 0.85,
                                                      ),
                                                      borderRadius:
                                                          const BorderRadius
                                                              .vertical(
                                                        top:
                                                            Radius.circular(3),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              );
                                            },
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        SizedBox(
                                          height: 16,
                                          child: Text(
                                            showLabel ? bucket.label : '',
                                            maxLines: 1,
                                            overflow: TextOverflow.clip,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: isSelected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: isSelected
                                                  ? theme.colorScheme.onSurface
                                                  : statusColors.mutedText,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _TrendLegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _TrendLegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: statusColors.mutedText,
          ),
        ),
      ],
    );
  }
}
