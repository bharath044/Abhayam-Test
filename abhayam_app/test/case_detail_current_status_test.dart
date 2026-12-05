import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:abhayam_app/core/models.dart';
import 'package:abhayam_app/core/services.dart';
import 'package:abhayam_app/screens/case_detail_screen.dart';

void main() {
  test('legacy pending assignment is ongoing; terminal and unassigned stay intact', () {
    SosCase c(String status, String? staff) => SosCase(
      id: 'test', beneficiaryId: 'ben', status: status,
      assignedVolunteerId: staff, triggeredAt: DateTime(2026),
    );
    expect(c('triggered', 'staff').currentStatus, 'volunteer_assigned');
    expect(c('pending', 'staff').currentStatus, 'volunteer_assigned');
    expect(c('triggered', null).currentStatus, 'triggered');
    expect(c('triggered', 'none').currentStatus, 'triggered');
    expect(c('cancelled', 'staff').currentStatus, 'cancelled');
    expect(c('resolved', 'staff').currentStatus, 'resolved');
  });

  testWidgets('old request-sent timeline cannot override saved assignment header', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Api.invalidateCache();
    final row = <String, dynamic>{
      'id': 'detail-assigned', 'case_number': 'REQ-TEST-6085',
      'beneficiary_id': 'test-ben', 'beneficiary_name': 'Test',
      'status': 'volunteer_assigned', 'assigned_volunteer_id': 'test-staff',
      'assigned_staff_name': 'Test Executive', 'hospital_name': 'Ganga Hospital',
      'notes': 'Service: IP Service | Problem: Admission',
      'triggered_at': '2026-09-15T06:00:00Z',
    };
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: CaseDetailScreen(sosCase: SosCase.fromJson(row))));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Field Executive Assigned'), findsWidgets);
      expect(find.text('Awaiting Coordinator Allocation'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 4));
    }, () => MockClient((request) async {
      final data = request.url.path.endsWith('/sos_cases') ? [row]
          : request.url.path.endsWith('/case_updates') ? [{
              'id': 'old-event', 'case_id': 'detail-assigned', 'status': 'triggered',
              'note': 'Request sent', 'created_at': '2026-09-15T06:00:00Z',
            }] : [];
      return http.Response(jsonEncode(data), 200);
    }));
  });
}
