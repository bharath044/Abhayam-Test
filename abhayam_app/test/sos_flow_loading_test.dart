import 'dart:async';

import 'package:abhayam_app/core/async_ui.dart';
import 'package:abhayam_app/core/services.dart';
import 'package:abhayam_app/screens/beneficiary/sos_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> holdRequest(WidgetTester tester) async {
  final gesture = await tester.startGesture(tester.getCenter(
    find.byKey(const ValueKey('service-request-progress')),
  ));
  // Let GestureDetector's tap-down deadline expire before timing the hold.
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 3100));
  await gesture.up();
  await tester.pump();
}

void expectLoading(WidgetTester tester, String label) {
  expect(find.text(label), findsOneWidget);
  expect(find.text('HOLD 3 SEC'), findsNothing);
  expect(find.textContaining('0 seconds'), findsNothing);
  final indicator = tester.widget<AppProgressIndicator>(
    find.byKey(const ValueKey('service-request-progress')),
  );
  expect(indicator.value, isNull);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Api.invalidateCache();
    DataService.clearLocalCache();
  });

  testWidgets('Loading covers active-case and hospital fetches; ignores repeat holds', (tester) async {
    final cases = Completer<http.Response>();
    final hospitals = Completer<http.Response>();
    var caseReads = 0;
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: SosFlowScreen(initialService: 'IP Service')));
      await holdRequest(tester);
      expectLoading(tester, 'Loading service options…');
      await holdRequest(tester);
      expect(caseReads, 1);
      cases.complete(http.Response('[]', 200));
      await tester.pump();
      expectLoading(tester, 'Loading service options…');
      hospitals.complete(http.Response('[]', 200));
      await tester.pumpAndSettle();
      expect(find.text('SUBMIT IP SERVICE REQUEST'), findsOneWidget);
      expect(find.text('Loading service options…'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => MockClient((request) async {
      if (request.url.path.contains('sos_cases')) {
        caseReads++;
        return cases.future;
      }
      if (request.url.path.contains('hospitals')) return hospitals.future;
      return http.Response('[]', 200);
    }));
  });

  testWidgets('Submitting keeps spinner active and recovers after a failed request', (tester) async {
    final response = Completer<http.Response>();
    var submissions = 0;
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: SosFlowScreen(initialService: 'IP Service')));
      await holdRequest(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('SUBMIT IP SERVICE REQUEST'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expectLoading(tester, 'Sending your request…');
      await holdRequest(tester);
      expect(submissions, 1);
      expectLoading(tester, 'Sending your request…');
      response.complete(http.Response('{"error":"unavailable"}', 503));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not send request:'), findsOneWidget);
      expect(find.text('HOLD 3 SEC'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => MockClient((request) async {
      if (request.method == 'POST' && request.url.path.contains('sos_cases')) {
        submissions++;
        return response.future;
      }
      return http.Response('[]', 200);
    }));
  });

  testWidgets('Leaving during loading does not open a late sheet', (tester) async {
    final response = Completer<http.Response>();
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: SosFlowScreen()));
      await holdRequest(tester);
      expectLoading(tester, 'Loading service options…');
      await tester.pumpWidget(const MaterialApp(home: Text('Previous screen')));
      response.complete(http.Response('[]', 200));
      await tester.pumpAndSettle();
      expect(find.text('Previous screen'), findsOneWidget);
      expect(find.text('Choose a service category to proceed'), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => MockClient((_) async => response.future));
  });
}
