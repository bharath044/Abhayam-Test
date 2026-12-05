import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abhayam_app/screens/other_services_screen.dart';
import 'package:abhayam_app/core/theme.dart';
import 'package:abhayam_app/core/models.dart';

void main() {
  testWidgets('OtherServicesTab renders cleanly on mobile 360x800 and 390x844', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final mockProfile = Profile(
      id: 'coord-1',
      fullName: 'Coordinator Test',
      role: 'coordinator',
      phone: '9876543210',
      isActive: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: OtherServicesTab(
            profile: mockProfile,
            isCoordinator: true,
          ),
        ),
      ),
    );

    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(OtherServicesTab), findsOneWidget);

    // Switch to 390x844
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(OtherServicesTab), findsOneWidget);
  });
}
