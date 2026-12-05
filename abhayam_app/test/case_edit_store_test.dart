import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:abhayam_app/core/api_client.dart';
import 'package:abhayam_app/core/case_edit_store.dart';
import 'package:abhayam_app/core/models.dart';

void main() {
  setUp(Api.invalidateCache);

  final original = <String, dynamic>{
    'id': 'case-test',
    'hospital_id': 'hosp_ganga',
    'hospital_name': 'Ganga Hospital',
    'assigned_volunteer_id': 'old-staff',
    'status': 'volunteer_assigned',
    'notes': 'Hospital: Ganga Hospital | Problem: Review',
  };
  final changes = <String, dynamic>{
    'hospital_id': 'hosp_psg',
    'assigned_volunteer_id': 'new-staff',
    'status': 'volunteer_assigned',
    'notes': 'Hospital: PSG Hospitals | Problem: Review',
  };

  test(
    'reads back the requested case and bypasses stale cached data',
    () async {
      var row = Map<String, dynamic>.from(original);
      final client = MockClient((request) async {
        if (request.method == 'PATCH') {
          expect(request.url.queryParameters['id'], 'eq.case-test');
          row.addAll(Map<String, dynamic>.from(jsonDecode(request.body)));
          row['hospital_name'] = 'PSG Hospitals';
          return http.Response('{"ok":true}', 200);
        }
        return http.Response(
          jsonEncode([
            {'id': 'other-case'},
            row,
          ]),
          200,
        );
      });
      await http.runWithClient(() async {
        await Api.get('/sos_cases'); // Cache the old hospital deliberately.
        final saved = await CaseEditStore.save('case-test', changes);
        expect(saved['hospital_name'], 'PSG Hospitals');
        expect(saved['assigned_volunteer_id'], 'new-staff');
      }, () => client);
    },
  );

  test('rejects success acknowledgement when data did not change', () async {
    await http.runWithClient(
      () async {
        await expectLater(
          CaseEditStore.save('case-test', changes),
          throwsStateError,
        );
      },
      () => MockClient(
        (request) async => http.Response(
          request.method == 'PATCH' ? '{"ok":true}' : jsonEncode([original]),
          200,
        ),
      ),
    );
  });

  test('propagates save failure without reading or claiming success', () async {
    await http.runWithClient(
      () async {
        await expectLater(
          CaseEditStore.save('case-test', changes),
          throwsException,
        );
      },
      () => MockClient((request) async {
        expect(request.method, 'PATCH');
        return http.Response('{"error":"Update rejected"}', 500);
      }),
    );
  });

  test('rejects missing request', () async {
    await http.runWithClient(() async {
      await expectLater(CaseEditStore.read('missing'), throwsStateError);
    }, () => MockClient((request) async => http.Response('[]', 200)));
  });

  test('does not use an unrelated PATCH row when readback fails', () async {
    await http.runWithClient(() async {
      await expectLater(CaseEditStore.save('case-test', changes), throwsStateError);
    }, () => MockClient((request) async => http.Response(
      jsonEncode(request.method == 'PATCH'
          ? {'id': 'another-case', ...changes} : []), 200)));
  });

  test('verifies raw saved notes when joined reads redact metadata', () async {
    const notes = 'Problem: Review ⟦BEN|Test|9000000001|Address⟧';
    await http.runWithClient(() async {
      final saved = await CaseEditStore.save('case-test', {'notes': notes});
      expect(saved['id'], 'case-test');
    }, () => MockClient((request) async => http.Response(jsonEncode(
      request.method == 'PATCH' ? {...original, 'notes': notes}
          : [{...original, 'notes': 'Problem: Review ⟦BEN|Test|9000000001|⟧'}]),
      200, headers: {'content-type': 'application/json; charset=utf-8'})));
  });

  test('unassignment remains null in the saved model', () async {
    final unassigned = {'assigned_volunteer_id': null, 'status': 'triggered'};
    await http.runWithClient(
      () async {
        final saved = SosCase.fromJson(
          await CaseEditStore.save('case-test', unassigned),
        );
        expect(saved.assignedVolunteerId, isNull);
        expect(saved.status, 'triggered');
      },
      () => MockClient(
        (request) async => http.Response(
          request.method == 'PATCH'
              ? '{"ok":true}'
              : jsonEncode([
                  {...original, ...unassigned},
                ]),
          200,
        ),
      ),
    );
  });

  test('current hospital wins over old hospital in notes', () {
    final saved = SosCase.fromJson({
      ...original,
      'hospital_id': 'hosp_psg',
      'hospital_name': 'PSG Hospitals',
    });
    expect(saved.hospitalName, 'PSG Hospitals');
  });

  for (final persistAssignment in [true, false]) {
    test('PSG unassigned to executive: persistence=$persistAssignment', () async {
      final row = <String, dynamic>{
        ...original,
        'hospital_id': 'hosp_psg',
        'hospital_name': 'PSG Hospitals',
        'assigned_volunteer_id': null,
        'assigned_staff_name': null,
        'status': 'triggered',
        'notes': 'Hospital: PSG Hospitals | Problem: Review',
      };
      await http.runWithClient(
        () async {
          final before = SosCase.fromJson(
            await CaseEditStore.read('case-test'),
          );
          expect(before.hospitalName, 'PSG Hospitals');
          expect(before.assignedVolunteerId, isNull);
          if (!persistAssignment) {
            await expectLater(
              CaseEditStore.save('case-test', changes),
              throwsStateError,
            );
            return;
          }
          await CaseEditStore.save('case-test', changes);
          // A new read models reopening the request rather than trusting selection.
          final reopened = SosCase.fromJson(
            await CaseEditStore.read('case-test'),
          );
          expect(reopened.hospitalName, 'PSG Hospitals');
          expect(reopened.assignedVolunteerId, 'new-staff');
          expect(reopened.assignedStaffName, 'Test Executive');
          expect(reopened.status, 'volunteer_assigned');
        },
        () => MockClient((request) async {
          if (request.method == 'PATCH') {
            final body = Map<String, dynamic>.from(jsonDecode(request.body));
            expect(body['hospital_id'], 'hosp_psg');
            row.addAll(body);
            row['assigned_volunteer_id'] = persistAssignment
                ? 'new-staff'
                : null;
            row['assigned_staff_name'] = persistAssignment
                ? 'Test Executive'
                : null;
            return http.Response('{"ok":true}', 200);
          }
          return http.Response(jsonEncode([row]), 200);
        }),
      );
    });
  }
}
