import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xrempit/Admins/assign_officer_dialog.dart';
import 'package:xrempit/Services/admin_audit_service.dart';
import 'package:xrempit/Theme/app_theme.dart';

void main() {
  final sampleOfficers = [
    const RegisteredOfficer(
      uid: 'uid-1',
      name: 'Insp. Farid Hakim',
      badgeNumber: 'PDRM-4021',
      station: 'Balai Polis Sungai Nibong',
      email: 'farid@pdrm.gov.my',
    ),
    const RegisteredOfficer(
      uid: 'uid-2',
      name: 'Sjn. Lim Wei',
      badgeNumber: 'PDRM-7780',
      station: 'IPD Timur Laut',
      email: 'lim@pdrm.gov.my',
    ),
  ];

  test('RegisteredOfficer.matchesQuery matches partial case-insensitive name and badge', () {
    final officer = sampleOfficers.first;
    expect(officer.matchesQuery(''), isTrue);
    expect(officer.matchesQuery('farid'), isTrue);
    expect(officer.matchesQuery('pdrm-40'), isTrue);
    expect(officer.matchesQuery('4021'), isTrue);
    expect(officer.matchesQuery('sungai'), isFalse);
    expect(officer.matchesQuery('9999'), isFalse);
  });

  testWidgets('showAssignOfficerDialog filters by badge/name and returns selected officer', (tester) async {
    RegisteredOfficer? picked;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                picked = await showAssignOfficerDialog(
                  context,
                  reportId: 'ILL0020',
                  currentOfficerUid: 'uid-1',
                  currentOfficerLabel: 'Insp. Farid Hakim (PDRM-4021)',
                  loadOfficers: () async => sampleOfficers,
                );
              },
              child: const Text('Open Picker'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Picker'));
    await tester.pumpAndSettle();

    expect(find.text('Insp. Farid Hakim'), findsOneWidget);
    expect(find.text('Sjn. Lim Wei'), findsOneWidget);
    expect(find.text('Assigned'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '7780');
    await tester.pumpAndSettle();

    expect(find.text('Sjn. Lim Wei'), findsOneWidget);
    expect(find.text('Insp. Farid Hakim'), findsNothing);

    // Confirm starts disabled before choosing an officer
    final confirmFinder = find.widgetWithText(ElevatedButton, 'Confirm');
    expect(confirmFinder, findsOneWidget);
    expect(tester.widget<ElevatedButton>(confirmFinder).onPressed, isNull);

    await tester.tap(find.text('Sjn. Lim Wei'));
    await tester.pumpAndSettle();

    // Selecting highlights the officer with a check icon without closing yet
    expect(picked, isNull);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(tester.widget<ElevatedButton>(confirmFinder).onPressed, isNotNull);

    await tester.tap(confirmFinder);
    await tester.pumpAndSettle();

    expect(picked, isNotNull);
    expect(picked!.uid, 'uid-2');
    expect(picked!.badgeNumber, 'PDRM-7780');
    expect(tester.takeException(), isNull);
  });
}
