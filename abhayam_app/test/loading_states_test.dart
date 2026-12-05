import 'dart:async';
import 'dart:convert';
import 'package:abhayam_app/core/api_client.dart';
import 'package:abhayam_app/core/models.dart';
import 'package:abhayam_app/core/services.dart';
import 'package:abhayam_app/screens/beneficiary/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Api.invalidateCache();
    DataService.clearLocalCache();
  });

  test('Polling emits a successful empty first response', () async {
    await http.runWithClient(() async {
      final rows = await PgStream('notifications').map((rows) => rows).first;
      expect(rows, isEmpty);
    }, () => MockClient((_) async => http.Response('[]', 200)));
  });

  test('Polling exposes initial failures when requested', () async {
    await http.runWithClient(() async {
      await expectLater(PgStream('notifications', emitErrors: true)
          .map((rows) => rows).first, throwsA(isA<Exception>()));
    }, () => MockClient((_) async => http.Response('{"error":"unavailable"}', 503)));
  });

  testWidgets('Profile waits for all sections, then publishes them together', (tester) async {
    final beneficiary = Completer<http.Response>();
    final contacts = Completer<http.Response>();
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: ProfileScreen(profile:
        Profile(id: 'profile-loading-test', role: 'beneficiary', fullName: 'Test Member'))));
      await tester.pump();
      expect(find.text('Loading your profile…'), findsOneWidget);
      expect(find.text('Personal Details'), findsNothing);
      beneficiary.complete(http.Response(jsonEncode([{
        'id': AuthService.currentUserId, 'age': 65, 'sex': 'Male',
        'blood_group': 'O+ve', 'beneficiary_code': 'BEN-TEST',
      }]), 200));
      await tester.pump();
      expect(find.text('Personal Details'), findsNothing);
      expect(find.text('Loading your profile…'), findsOneWidget);
      contacts.complete(http.Response('[]', 200));
      await tester.pumpAndSettle();
      expect(find.text('Loading your profile…'), findsNothing);
      expect(find.text('65 yrs (Male)'), findsOneWidget);
      expect(find.text('O+ve'), findsOneWidget);
      expect(find.textContaining('BEN-TEST'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => MockClient((request) async {
      if (request.url.path.contains('beneficiaries')) return beneficiary.future;
      if (request.url.path.contains('emergency_contacts')) return contacts.future;
      return http.Response('[]', 200);
    }));
  });

  testWidgets('Profile failure shows Retry instead of missing personal data', (tester) async {
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: ProfileScreen(profile:
        Profile(id: 'profile-error-test', role: 'beneficiary', fullName: 'Test Member'))));
      await tester.pumpAndSettle();
      expect(find.text('Unable to load your profile.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Personal Details'), findsNothing);
    }, () => MockClient((_) async => http.Response('{"error":"unavailable"}', 503)));
  });
}
