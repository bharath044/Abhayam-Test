import 'dart:async';

import 'package:abhayam_app/core/logout_progress.dart';
import 'package:abhayam_app/core/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    supa.auth.beforeSignOut = null;
  });

  testWidgets('Android blocks taps, back and duplicate logout until cleanup completes', (tester) async {
    final cleanup = Completer<void>();
    final signOut = Completer<void>();
    var signOutCalls = 0;
    var backgroundTaps = 0;
    supa.auth.beforeSignOut = () {
      signOutCalls++;
      return signOut.future;
    };
    late BuildContext pageContext;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      pageContext = context;
      return Scaffold(body: TextButton(
        onPressed: () => backgroundTaps++, child: const Text('Background action'),
      ));
    })));

    final pending = logoutWithProgress(pageContext, beforeLogout: () => cleanup.future);
    await tester.pump();
    expect(find.text('Logging out…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(await logoutWithProgress(pageContext), isFalse);
    await tester.tapAt(tester.getCenter(find.text('Background action')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(backgroundTaps, 0);
    expect(find.text('Logging out…'), findsOneWidget);
    expect(signOutCalls, 0);

    cleanup.complete();
    await tester.pump();
    expect(signOutCalls, 1);
    expect(find.text('Logging out…'), findsOneWidget);
    signOut.complete();
    await tester.pumpAndSettle();
    expect(await pending, isTrue);
    expect(find.text('Logging out…'), findsNothing);
    await tester.tap(find.text('Background action'));
    expect(backgroundTaps, 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('Failure removes spinner and permits retry', (tester) async {
    late BuildContext pageContext;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      pageContext = context;
      return const Scaffold(body: Text('Home'));
    })));
    supa.auth.beforeSignOut = () async => throw Exception('Delayed cleanup failed');
    final first = logoutWithProgress(pageContext);
    await tester.pumpAndSettle();
    expect(await first, isFalse);
    expect(find.text('Logging out…'), findsNothing);
    expect(find.text('Could not log out. Please try again.'), findsOneWidget);

    supa.auth.beforeSignOut = () async {};
    final retry = logoutWithProgress(pageContext);
    await tester.pumpAndSettle();
    expect(await retry, isTrue);
    expect(find.text('Logging out…'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('Other platforms retain logout without the APK spinner', (tester) async {
    final signOut = Completer<void>();
    supa.auth.beforeSignOut = () => signOut.future;
    late BuildContext pageContext;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      pageContext = context;
      return const Scaffold();
    })));
    final pending = logoutWithProgress(pageContext);
    await tester.pump();
    expect(find.text('Logging out…'), findsNothing);
    signOut.complete();
    await tester.pumpAndSettle();
    expect(await pending, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
