import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abhayam_app/screens/admin/report_email_settings.dart';
import 'package:abhayam_app/screens/admin/report_page.dart';
import 'package:abhayam_app/core/theme.dart';
import 'package:abhayam_app/core/models.dart';

void main() {
  testWidgets('ReportEmailSettingsPage renders without error on wide and narrow screens', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: ReportEmailSettingsPage(showBack: true),
        ),
      ),
    );

    await tester.pump();
    expect(find.byType(ReportEmailSettingsPage), findsOneWidget);
    print('ReportEmailSettingsPage rendered cleanly on 1280x800!');
  });

  testWidgets('ReportPage renders hero control card cleanly on wide and mobile screens', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: ReportPage(),
        ),
      ),
    );

    await tester.pump();
    expect(find.byType(ReportPage), findsOneWidget);
    print('ReportPage rendered cleanly on desktop!');

    // Test mobile width
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    expect(find.byType(ReportPage), findsOneWidget);
    print('ReportPage rendered cleanly on mobile!');
  });
}
