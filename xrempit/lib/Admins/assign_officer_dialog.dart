import 'package:flutter/material.dart';

import '../Services/admin_audit_service.dart';
import '../Theme/app_theme.dart';

Future<RegisteredOfficer?> showAssignOfficerDialog(
  BuildContext context, {
  required String reportId,
  String currentOfficerUid = '',
  String currentOfficerLabel = '',
  Future<List<RegisteredOfficer>> Function()? loadOfficers,
}) {
  return showDialog<RegisteredOfficer>(
    context: context,
    builder: (_) => _AssignOfficerDialog(
      reportId: reportId,
      currentOfficerUid: currentOfficerUid,
      currentOfficerLabel: currentOfficerLabel,
      loadOfficers: loadOfficers ?? fetchRegisteredOfficers,
    ),
  );
}

class _AssignOfficerDialog extends StatefulWidget {
  final String reportId;
  final String currentOfficerUid;
  final String currentOfficerLabel;
  final Future<List<RegisteredOfficer>> Function() loadOfficers;

  const _AssignOfficerDialog({
    required this.reportId,
    required this.currentOfficerUid,
    required this.currentOfficerLabel,
    required this.loadOfficers,
  });

  @override
  State<_AssignOfficerDialog> createState() => _AssignOfficerDialogState();
}

class _AssignOfficerDialogState extends State<_AssignOfficerDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  late Future<List<RegisteredOfficer>> _officersFuture;
  String _query = '';
  RegisteredOfficer? _selectedOfficer;

  @override
  void initState() {
    super.initState();
    _officersFuture = widget.loadOfficers();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);
    final isReassign = widget.currentOfficerUid.trim().isNotEmpty ||
        widget.currentOfficerLabel.trim().isNotEmpty;

    return AlertDialog(
      title: Text(
        isReassign
            ? 'Reassign Officer (${widget.reportId})'
            : 'Assign Officer (${widget.reportId})',
      ),
      content: SizedBox(
        width: 440,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.currentOfficerLabel.trim().isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: statusColors.inputFill,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.local_police_outlined,
                        size: 16,
                        color: statusColors.inProgress,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Currently assigned: ${widget.currentOfficerLabel}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _searchCtrl,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: 'Search by name or badge ID...',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: FutureBuilder<List<RegisteredOfficer>>(
                  future: _officersFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const SizedBox(
                        height: 140,
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.hasError) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Could not load registered officers.',
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: () {
                                setState(() {
                                  _officersFuture = widget.loadOfficers();
                                });
                              },
                              icon: const Icon(Icons.refresh, size: 18),
                              label: const Text('Retry'),
                            ),
                          ],
                        ),
                      );
                    }

                    final allOfficers =
                        snapshot.data ?? const <RegisteredOfficer>[];
                    final filtered = allOfficers
                        .where((officer) => officer.matchesQuery(_query))
                        .toList();

                    if (allOfficers.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'No registered police officers found.',
                          style: TextStyle(color: statusColors.mutedText),
                          textAlign: TextAlign.center,
                        ),
                      );
                    }

                    if (filtered.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'No officers match "${_query.trim()}".',
                          style: TextStyle(color: statusColors.mutedText),
                          textAlign: TextAlign.center,
                        ),
                      );
                    }

                    return ListView.separated(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final officer = filtered[index];
                        final isDark = theme.brightness == Brightness.dark;
                        final isCurrent =
                            widget.currentOfficerUid.isNotEmpty &&
                                officer.uid == widget.currentOfficerUid;
                        final isSelected = _selectedOfficer?.uid == officer.uid;

                        final tileColor = isSelected
                            ? theme.colorScheme.secondary
                                .withValues(alpha: isDark ? 0.24 : 0.14)
                            : isCurrent
                                ? statusColors.inProgress
                                    .withValues(alpha: isDark ? 0.10 : 0.06)
                                : statusColors.inputFill;
                        final borderColor = isSelected
                            ? theme.colorScheme.secondary
                            : isCurrent
                                ? statusColors.inProgress.withValues(alpha: 0.5)
                                : statusColors.cardBorder;

                        return Material(
                          color: tileColor,
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              setState(() => _selectedOfficer = officer);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: borderColor,
                                  width: isSelected ? 1.8 : 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 16,
                                    backgroundColor: (isSelected
                                            ? theme.colorScheme.secondary
                                            : statusColors.inProgress)
                                        .withValues(alpha: isSelected ? 0.24 : 0.14),
                                    child: Icon(
                                      Icons.local_police_outlined,
                                      size: 16,
                                      color: isSelected
                                          ? theme.colorScheme.secondary
                                          : statusColors.inProgress,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          officer.displayName,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: isSelected
                                                ? theme.colorScheme.secondary
                                                : theme.colorScheme.onSurface,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          [
                                            if (officer.badgeNumber.isNotEmpty)
                                              officer.badgeNumber,
                                            if (officer.station.isNotEmpty)
                                              officer.station,
                                          ].join(' · '),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: statusColors.mutedText,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isCurrent) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: statusColors.inProgress,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        'Assigned',
                                        style: TextStyle(
                                          color: theme.colorScheme.onSecondary,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (isSelected) ...[
                                    const SizedBox(width: 8),
                                    Icon(
                                      Icons.check_circle,
                                      size: 20,
                                      color: theme.colorScheme.secondary,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _selectedOfficer != null &&
                  _selectedOfficer!.uid != widget.currentOfficerUid
              ? () => Navigator.pop(context, _selectedOfficer)
              : null,
          child: const Text('Confirm'),
        ),
      ],
    );
  }
}
