import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xrempit/Models/user_role.dart';
import 'package:xrempit/Pages/signup_screen.dart';
import 'package:xrempit/Routes/app_routes.dart';
import 'package:xrempit/Services/auth_service.dart';
import 'package:xrempit/Theme/app_theme.dart';

void main() {
  group('UserRole parsing & routing', () {
    test('normalizes case and whitespace and defaults unknown to civilian', () {
      expect(parseUserRole('police'), UserRole.police);
      expect(parseUserRole(' Police '), UserRole.police);
      expect(parseUserRole('ADMIN'), UserRole.admin);
      expect(parseUserRole('user'), UserRole.civilian);
      expect(parseUserRole(null), UserRole.civilian);
      expect(parseUserRole('guest'), UserRole.civilian);
    });

    test('resolveHomeForRole selects matching destination widget', () {
      Widget resolve(String? role) => resolveHomeForRole(
            role,
            civilianBuilder: () => const Text('CIVILIAN'),
            policeBuilder: () => const Text('POLICE'),
            adminBuilder: () => const Text('ADMIN'),
          );

      expect((resolve('police') as Text).data, 'POLICE');
      expect((resolve('admin') as Text).data, 'ADMIN');
      expect((resolve('user') as Text).data, 'CIVILIAN');
      expect((resolve(null) as Text).data, 'CIVILIAN');
    });

    test('AppRoutes exposes policeHome route constant', () {
      expect(AppRoutes.policeHome, '/police-home');
    });
  });

  group('validateOfficerRegistration', () {
    test('skips officer validation for standard civilian signup', () {
      expect(
        validateOfficerRegistration(
          isPoliceSignup: false,
          badgeNumber: '',
          station: '',
          verificationCode: '',
        ),
        isNull,
      );
    });

    test('requires badge, station, and valid verification code for police signup',
        () {
      expect(
        validateOfficerRegistration(
          isPoliceSignup: true,
          badgeNumber: '',
          station: 'IPD Timur Laut',
          verificationCode: policeVerificationCode,
        ),
        isNotNull,
      );
      expect(
        validateOfficerRegistration(
          isPoliceSignup: true,
          badgeNumber: 'PDRM-1042',
          station: '',
          verificationCode: policeVerificationCode,
        ),
        isNotNull,
      );
      expect(
        validateOfficerRegistration(
          isPoliceSignup: true,
          badgeNumber: 'PDRM-1042',
          station: 'IPD Timur Laut',
          verificationCode: 'WRONG-CODE',
        ),
        isNotNull,
      );
      expect(
        validateOfficerRegistration(
          isPoliceSignup: true,
          badgeNumber: 'PDRM-1042',
          station: 'IPD Timur Laut',
          verificationCode: policeVerificationCode,
        ),
        isNull,
      );
    });
  });

  testWidgets('SignupScreen reveals officer fields only when Police toggle is on',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: SignupScreen(onTap: () {}),
      ),
    );

    expect(find.text('Badge Number'), findsNothing);
    expect(find.text('Police Station / Unit'), findsNothing);
    expect(find.text('Officer Verification Code'), findsNothing);

    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();

    expect(find.text('Badge Number'), findsOneWidget);
    expect(find.text('Police Station / Unit'), findsOneWidget);
    expect(find.text('Officer Verification Code'), findsOneWidget);
  });

  group('buildSignupUserPayload', () {
    test('rejects police payload when officer fields are invalid', () {
      expect(
        () => buildSignupUserPayload(
          name: 'Insp. Johan',
          email: 'johan@pdrm.gov.my',
          isPoliceSignup: true,
          badgeNumber: '',
          station: 'IPD Timur Laut',
          verificationCode: 'WRONG',
        ),
        throwsArgumentError,
      );
    });

    test('builds immutable verified police and civilian payloads', () {
      final policeData = buildSignupUserPayload(
        name: ' Insp. Johan ',
        email: ' johan@pdrm.gov.my ',
        isPoliceSignup: true,
        badgeNumber: ' PDRM-1042 ',
        station: ' IPD Timur Laut ',
        verificationCode: policeVerificationCode,
      );
      expect(policeData['role'], 'police');
      expect(policeData['badgeNumber'], 'PDRM-1042');
      expect(policeData['station'], 'IPD Timur Laut');
      expect(policeData['isVerifiedOfficer'], isTrue);

      final civilianData = buildSignupUserPayload(
        name: 'Ali',
        email: 'ali@usm.my',
        isPoliceSignup: false,
        badgeNumber: 'IGNORED',
        station: 'IGNORED',
        verificationCode: policeVerificationCode,
      );
      expect(civilianData['role'], 'user');
      expect(civilianData.containsKey('badgeNumber'), isFalse);
      expect(civilianData.containsKey('isVerifiedOfficer'), isFalse);
    });
  });

  testWidgets(
      'buildRoleRouteFromStream recovers when profile doc appears after signup',
      (tester) async {
    final controller = StreamController<Map<String, dynamic>?>();
    addTearDown(controller.close);

    await tester.pumpWidget(
      MaterialApp(
        home: buildRoleRouteFromStream(
          profileStream: controller.stream,
          civilianBuilder: () => const Text('CIVILIAN'),
          policeBuilder: () => const Text('POLICE'),
          adminBuilder: () => const Text('ADMIN'),
          onMissingProfileBack: () async {},
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Profile doc not created yet right after createUserWithEmailAndPassword
    controller.add(null);
    await tester.pump();
    expect(find.text('User data not found'), findsOneWidget);

    // Profile doc write completes shortly after — should route to Police automatically
    controller.add({'role': 'police'});
    await tester.pump();
    expect(find.text('POLICE'), findsOneWidget);
  });
}
