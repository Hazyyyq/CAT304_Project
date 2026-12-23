import 'package:flutter/material.dart';

import '../Theme/app_theme.dart';

class StatusPill extends StatelessWidget {
  final String status;
  final String type;

  const StatusPill({
    super.key,
    required this.status,
    this.type = '',
  });

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);
    final normalizedStatus = status.trim().toLowerCase();

    final Color bgColor = statusColors.colorForStatus(status, type: type);

    final String label;
    final IconData icon;
    if (normalizedStatus == 'solved' || normalizedStatus == 'resolved') {
      label = 'RESOLVED';
      icon = Icons.check_circle_outline;
    } else if (normalizedStatus == 'in progress') {
      label = 'IN PROGRESS';
      icon = Icons.sync;
    } else if (normalizedStatus == 'unresolved') {
      label = 'UNRESOLVED';
      icon = Icons.report_off_outlined;
    } else {
      label = status.trim().isEmpty ? 'PENDING' : status.trim().toUpperCase();
      icon = Icons.schedule;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
