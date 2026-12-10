import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:xrempit/Components/button_mng.dart';
import 'package:xrempit/Components/profile_block.dart';
import 'package:xrempit/Components/report_block.dart';
import 'package:xrempit/Components/text_file_mng.dart';
import 'package:xrempit/Components/xrempit_logo.dart';
import 'package:xrempit/Pages/login_screen.dart';
import 'package:xrempit/Pages/report_screen.dart';
import 'package:xrempit/Services/fetch_report_service.dart';
import 'package:xrempit/Theme/app_theme.dart';
import 'package:xrempit/main.dart';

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

    expect(find.text('ILL0001'), findsOneWidget);
    expect(find.text('Illegal Racing'), findsOneWidget);
    expect(find.text('PENDING'), findsOneWidget);
    expect(find.text('Late night street racing'), findsOneWidget);
  });

  testWidgets('ButtonMng disables tap and shows spinner when isLoading',
      (WidgetTester tester) async {
    var tapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: ButtonMng(
            text: 'Submitting',
            isLoading: true,
            onTap: () => tapped = true,
          ),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(ButtonMng));
    expect(tapped, isFalse);
  });

  testWidgets('ReportBlock and ProfileBlock render cleanly at 320px dark mode',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  ReportBlock(
                    reportId: 'SOS0009',
                    title: 'SOS',
                    description:
                        'Very long incident description with many words to ensure wrapping behaves properly on narrow screens.',
                    date: '2026-12-10',
                    status: 'Pending',
                    location: 'Jalan Sultan Azlan Shah near USM Penang gate',
                    time: '23:45:00',
                    type: 'SOS',
                  ),
                  ProfileBlock(
                    text: 'Email',
                    detailsText: 'very.long.student.email.address@student.usm.my',
                    typeDetails: 'email',
                    isEditable: false,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('SOS'), findsWidgets);
    expect(find.text('SOS0009'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('reportPriorityRank orders Pending SOS before Pending and Solved', () {
    expect(reportPriorityRank('Pending', 'SOS'), 0);
    expect(reportPriorityRank('Pending', 'Accident'), 1);
    expect(reportPriorityRank('Solved', 'SOS'), 2);
  });

  testWidgets('AppTheme provides Light, Dark, and fallback status colors',
      (WidgetTester tester) async {
    final light = AppTheme.light();
    final dark = AppTheme.dark();

    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.colorScheme.primary, const Color(0xFFDC2626));
    expect(dark.colorScheme.primary, const Color(0xFFEF4444));
    expect(light.extension<XRempitStatusColors>(), isNotNull);
    expect(dark.extension<XRempitStatusColors>(), isNotNull);
    expect(appThemeMode.value, ThemeMode.system);

    late XRempitStatusColors fallbackColors;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            fallbackColors = XRempitStatusColors.of(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(fallbackColors.sos, const Color(0xFFDC2626));
    expect(fallbackColors.solved, const Color(0xFF059669));
  });

  testWidgets('XRempitBrandMark renders X and Rempit wordmark',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: XRempitBrandMark(),
        ),
      ),
    );

    expect(find.text('XRempit'), findsOneWidget);
  });

  test('matchesReportFilter handles All, SOS, Pending, and Solved filters', () {
    expect(matchesReportFilter('All', 'Pending', 'SOS'), isTrue);
    expect(matchesReportFilter('All', 'Solved', 'Accident'), isTrue);
    expect(matchesReportFilter('SOS', 'Pending', 'SOS'), isTrue);
    expect(matchesReportFilter('SOS', 'Solved', 'SOS'), isFalse);
    expect(matchesReportFilter('Pending', 'Pending', 'Gathering'), isTrue);
    expect(matchesReportFilter('Solved', 'Solved', 'Illegal Racing'), isTrue);
    expect(matchesReportFilter('Solved', 'Pending', 'Illegal Racing'), isFalse);
  });

  testWidgets('LoginScreen ThemeToggleButton remains tappable on short 320x420 viewport',
      (WidgetTester tester) async {
    appThemeMode.value = ThemeMode.light;
    addTearDown(() => appThemeMode.value = ThemeMode.system);

    tester.view.physicalSize = const Size(320, 420);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ValueListenableBuilder<ThemeMode>(
        valueListenable: appThemeMode,
        builder: (context, mode, _) {
          return MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: mode,
            home: const LoginScreen(onTap: null),
          );
        },
      ),
    );

    await tester.tap(find.byType(ThemeToggleButton));
    await tester.pumpAndSettle();

    expect(appThemeMode.value, ThemeMode.dark);
  });

  testWidgets('HomeActionDock and ReportScreen buttons stay single-line at 320px width',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Column(
            children: [
              const Expanded(child: ReportScreen()),
              HomeActionDock(
                onReportsPressed: () {},
                onReportSightingPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );

    final liveReportsText = tester.widget<Text>(
      find.descendant(
        of: find.byType(HomeActionDock),
        matching: find.text('Live Reports'),
      ),
    );
    final reportSightingText = tester.widget<Text>(
      find.descendant(
        of: find.byType(HomeActionDock),
        matching: find.text('Report Sighting'),
      ),
    );
    final takePhotoText = tester.widget<Text>(find.text('Take Photo'));

    expect(liveReportsText.maxLines, 1);
    expect(reportSightingText.maxLines, 1);
    expect(takePhotoText.maxLines, 1);
    expect(tester.takeException(), isNull);
  });
}
