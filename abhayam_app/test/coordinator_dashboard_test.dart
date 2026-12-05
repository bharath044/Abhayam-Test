import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abhayam_app/screens/secretary/secretary_home.dart';
import 'package:abhayam_app/core/models.dart';

void main() {
  testWidgets('SecretaryHome tab switching test', (WidgetTester tester) async {
    final profile = Profile(
      id: 'sec-001',
      phone: '9999999999',
      fullName: 'Coordinator Bharath',
      role: 'coordinator',
    );

    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: SecretaryHome(profile: profile),
      ),
    );
    await tester.pumpAndSettle();
    print('SecretaryHome initially loaded!');

    // Find BottomNavigationBar
    expect(find.byType(BottomNavigationBar), findsOneWidget);

    // Tap Assign tab (index 1)
    await tester.tap(find.text('Assign'));
    await tester.pumpAndSettle();
    print('Tapped Assign tab!');

    // Tap Dashboard tab (index 0)
    final dashFinder = find.text('Dashboard');
    print('Dashboard finder count: ' + dashFinder.evaluate().length.toString());
    await tester.tap(dashFinder.first);
    await tester.pumpAndSettle();
    print('Tapped Dashboard tab!');
  });
}
