import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abhayam_app/screens/splash_screen.dart';

void main() {
  testWidgets('SplashScreen renders Abhayam logo and title cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SplashScreen(),
      ),
    );

    // Initial pump
    expect(find.text('ABHAYAM'), findsOneWidget);
    expect(find.text('Elder Healthcare & Support Network'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Pump some animation frames
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('ABHAYAM'), findsOneWidget);
  });
}
