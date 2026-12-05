import 'package:abhayam_app/core/dashboard_back_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var exits = 0;
  setUp(() {
    exits = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') exits++;
      return null;
    });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('Back returns from tab, Cancel stays, Exit closes exactly once', (tester) async {
    var atHome = false;
    await tester.pumpWidget(MaterialApp(home: StatefulBuilder(builder: (context, setState) {
      return DashboardBackScope(
        isHome: atHome,
        onBackToHome: () => setState(() => atHome = true),
        child: Scaffold(body: Text(atHome ? 'Dashboard' : 'Profile')),
      );
    })));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(exits, 0);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Exit ABHAYAM?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(exits, 0);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exit'));
    await tester.pumpAndSettle();
    expect(exits, 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('Detail routes and dialogs go back without closing the app', (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: navigator, home: DashboardBackScope(
      isHome: true, onBackToHome: () {}, child: const Scaffold(body: Text('Dashboard')),
    )));
    navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Case details'))));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Case details'), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    expect(exits, 0);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    // Back on the confirmation itself is Cancel, never another exit prompt.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(exits, 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('Open drawer consumes Back before the exit confirmation', (tester) async {
    final scaffold = GlobalKey<ScaffoldState>();
    await tester.pumpWidget(MaterialApp(home: DashboardBackScope(
      isHome: true, onBackToHome: () {}, child: Scaffold(key: scaffold,
        drawer: const Drawer(child: Text('Menu')), body: const Text('Dashboard')),
    )));
    scaffold.currentState!.openDrawer();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(scaffold.currentState!.isDrawerOpen, false);
    expect(find.byType(AlertDialog), findsNothing);
    expect(exits, 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
