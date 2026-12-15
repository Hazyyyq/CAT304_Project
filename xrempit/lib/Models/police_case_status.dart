enum CaseStatus {
  pending,
  inProgress,
  unresolved,
  resolved,
}

const List<CaseStatus> policeActionStatuses = [
  CaseStatus.inProgress,
  CaseStatus.unresolved,
  CaseStatus.resolved,
];

extension CaseStatusX on CaseStatus {
  String get firestoreValue {
    switch (this) {
      case CaseStatus.pending:
        return 'Pending';
      case CaseStatus.inProgress:
        return 'In Progress';
      case CaseStatus.unresolved:
        return 'Unresolved';
      case CaseStatus.resolved:
        return 'Resolved';
    }
  }

  bool get isResolved => this == CaseStatus.resolved;
}

CaseStatus parseCaseStatus(String? raw) {
  switch ((raw ?? '').trim().toLowerCase()) {
    case 'in progress':
      return CaseStatus.inProgress;
    case 'unresolved':
      return CaseStatus.unresolved;
    case 'resolved':
    case 'solved':
      return CaseStatus.resolved;
    case 'pending':
    default:
      return CaseStatus.pending;
  }
}

bool isVisibleOnPublicMap({
  required String? status,
  required DateTime? reportTime,
  DateTime? now,
}) {
  if (parseCaseStatus(status).isResolved) return false;
  if (reportTime == null) return true;
  final effectiveNow = now ?? DateTime.now();
  if (effectiveNow.isBefore(reportTime)) return true;
  return effectiveNow.difference(reportTime) < const Duration(hours: 24);
}

int policePriorityRank(String? status, [String? type]) {
  final parsed = parseCaseStatus(status);
  switch (parsed) {
    case CaseStatus.pending:
      return 0;
    case CaseStatus.inProgress:
      return 1;
    case CaseStatus.unresolved:
      return 2;
    case CaseStatus.resolved:
      return 3;
  }
}
