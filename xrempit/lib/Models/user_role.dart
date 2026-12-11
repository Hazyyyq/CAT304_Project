enum UserRole {
  civilian,
  police,
  admin,
}

// TODO: Move officer verification code check to server-side validation before production.
const String policeVerificationCode = 'XREMPIT-PDRM-2026';

UserRole parseUserRole(String? rawRole) {
  switch ((rawRole ?? '').trim().toLowerCase()) {
    case 'police':
      return UserRole.police;
    case 'admin':
      return UserRole.admin;
    case 'user':
    default:
      return UserRole.civilian;
  }
}

String? validateOfficerRegistration({
  required bool isPoliceSignup,
  required String badgeNumber,
  required String station,
  required String verificationCode,
}) {
  if (!isPoliceSignup) return null;
  if (badgeNumber.trim().isEmpty) return 'Badge number is required.';
  if (station.trim().isEmpty) return 'Police station / unit is required.';
  if (verificationCode.trim() != policeVerificationCode) {
    return 'Invalid officer verification code.';
  }
  return null;
}

Map<String, dynamic> buildSignupUserPayload({
  required String name,
  required String email,
  required bool isPoliceSignup,
  required String badgeNumber,
  required String station,
  required String verificationCode,
}) {
  final officerError = validateOfficerRegistration(
    isPoliceSignup: isPoliceSignup,
    badgeNumber: badgeNumber,
    station: station,
    verificationCode: verificationCode,
  );
  if (officerError != null) {
    throw ArgumentError(officerError);
  }

  final payload = <String, dynamic>{
    'name': name.trim(),
    'email': email.trim(),
    'role': isPoliceSignup ? 'police' : 'user',
  };
  if (isPoliceSignup) {
    payload['badgeNumber'] = badgeNumber.trim();
    payload['station'] = station.trim();
    payload['isVerifiedOfficer'] = true;
  }
  return Map<String, dynamic>.unmodifiable(payload);
}
