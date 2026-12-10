import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:xrempit/Components/button_mng.dart';
import 'package:xrempit/Components/report_block.dart';
import 'package:xrempit/Components/text_file_mng.dart';
import 'package:xrempit/Services/fetch_report_service.dart';

void main() {
  testWidgets('ButtonMng renders label and triggers onTap',
      (WidgetTester tester) async {
    var tapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ButtonMng(
            text: 'Sign In',
            onTap: () => tapped = true,
          ),
        ),
      ),
    );

    expect(find.text('Sign In'), findsOneWidget);
    await tester.tap(find.text('Sign In'));
    expect(tapped, isTrue);
  });

  testWidgets('TextFieldMng applies hintText and obscureText',
      (WidgetTester tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextFieldMng(
            controller: controller,
            hintText: 'Password',
            obscureText: true,
          ),
        ),
      ),
    );

    expect(find.text('Password'), findsOneWidget);
    final textField = tester.widget<TextField>(find.byType(TextField));
    expect(textField.obscureText, isTrue);
  });

  testWidgets('ReportBlock displays report metadata',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReportBlock(
            reportId: 'ILL0001',
            title: 'Illegal Racing',
            description: 'Late night street racing',
            date: '2026-12-03',
            status: 'Pending',
            location: 'Main Road',
            time: '00:00:00',
            type: 'Illegal Racing',
          ),
        ),
      ),
    );

    expect(find.text('ILL0001  (Illegal Racing)'), findsOneWidget);
    expect(find.text('STATUS: Pending'), findsOneWidget);
    expect(find.text('Late night street racing'), findsOneWidget);
  });

  test('reportPriorityRank orders Pending SOS before Pending and Solved', () {
    expect(reportPriorityRank('Pending', 'SOS'), 0);
    expect(reportPriorityRank('Pending', 'Accident'), 1);
    expect(reportPriorityRank('Solved', 'SOS'), 2);
  });
}
