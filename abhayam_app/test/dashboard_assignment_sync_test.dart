import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:abhayam_app/core/models.dart';
import 'package:abhayam_app/core/services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Api.invalidateCache();
    SosService.clearRequests();
  });

  test('automatic polling follows remote status changes past an old local status', () async {
    final row = <String, dynamic>{'id': 'remote-transition', 'status': 'triggered'};
    final pending = Completer<void>();
    final ongoing = Completer<void>();
    final completed = Completer<void>();
    await http.runWithClient(() async {
      final sub = SosService.liveQueueStream().listen((cases) {
        if (cases.isEmpty) return;
        switch (cases.single.status) {
          case 'triggered': if (!pending.isCompleted) pending.complete();
          case 'under_treatment': if (!ongoing.isCompleted) ongoing.complete();
          case 'completed': if (!completed.isCompleted) completed.complete();
        }
      });
      try {
        await pending.future.timeout(const Duration(seconds: 6));
        // A historical timeline event must not pin the dashboard's current state.
        SosService.noteLiveStatus('remote-transition', 'volunteer_assigned');
        row['status'] = 'under_treatment';
        await ongoing.future.timeout(const Duration(seconds: 7));
        row['status'] = 'completed';
        await completed.future.timeout(const Duration(seconds: 7));
      } finally {
        await sub.cancel();
      }
    }, () => MockClient((request) async => http.Response(
      jsonEncode(request.url.path.endsWith('/sos_cases') ? [row] : []), 200)));
  });

  test('confirmed status is published before a slow timeline write finishes', () async {
    final row = <String, dynamic>{'id': 'status-write', 'status': 'volunteer_assigned'};
    final historyStarted = Completer<void>();
    final releaseHistory = Completer<http.Response>();
    final shown = <String>[];
    await http.runWithClient(() async {
      await SosService.refreshLiveQueueNow();
      final sub = SosService.liveQueueStream().listen((cases) {
        if (cases.isNotEmpty) shown.add(cases.single.status);
      });
      final update = SosService.addUpdate('status-write', 'under_treatment');
      try {
        await historyStarted.future.timeout(const Duration(seconds: 5));
        await Future<void>.delayed(Duration.zero);
        expect(shown, contains('under_treatment'));
      } finally {
        releaseHistory.complete(http.Response('{}', 200));
        await update;
        await sub.cancel();
      }
    }, () => MockClient((request) async {
      if (request.method == 'PATCH') row.addAll(Map<String, dynamic>.from(jsonDecode(request.body)));
      if (request.method == 'POST' && request.url.path.endsWith('/case_updates')) {
        historyStarted.complete();
        return releaseHistory.future;
      }
      return http.Response(jsonEncode(request.method == 'GET'
          ? (request.url.path.endsWith('/sos_cases') ? [row] : []) : {}), 200);
    }));
  });

  test(
    'assignment publishes confirmed ongoing case after cache changes',
    () async {
      final row = <String, dynamic>{
        'id': 'sync-case',
        'case_number': 'REQ-TEST-7516',
        'beneficiary_id': 'test-beneficiary',
        'status': 'triggered',
        'assigned_volunteer_id': null,
        'hospital_id': 'hosp_psg',
        'hospital_name': 'PSG Hospitals',
        'triggered_at': '2026-09-15T06:00:00Z',
      };
      var assignmentWrites = 0;
      final ready = Completer<void>();
      final assigned = Completer<SosCase>();
      final renamed = Completer<void>();
      await http.runWithClient(
        () async {
          final sub = SosService.liveQueueStream().listen((cases) {
            if (cases.isEmpty) return;
            final c = cases.first;
            if (c.status == 'triggered' && !ready.isCompleted) ready.complete();
            if (c.status == 'volunteer_assigned' && !assigned.isCompleted)
              assigned.complete(c);
            if (c.hospitalName == 'Updated Hospital Name' &&
                !renamed.isCompleted)
              renamed.complete();
          });
          try {
            await ready.future.timeout(const Duration(seconds: 5));
            await SosService.assignVolunteer(
              'sync-case',
              'sync-staff',
              'hosp_psg',
            );
            final shown = await assigned.future.timeout(
              const Duration(seconds: 5),
            );
            expect(shown.assignedVolunteerId, 'sync-staff');
            expect(shown.hospitalId, 'hosp_psg');
            expect(assignmentWrites, 1);
            // Polling must also publish display-only changes from another session.
            row['hospital_name'] = 'Updated Hospital Name';
            Api.invalidateCache();
            await SosService.refreshLiveQueueNow();
            await renamed.future.timeout(const Duration(seconds: 5));
          } finally {
            await sub.cancel();
          }
        },
        () => MockClient((request) async {
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode(request.url.path.endsWith('/sos_cases') ? [row] : []),
              200,
            );
          }
          if (request.method == 'PATCH' &&
              request.url.path.endsWith('/sos_cases')) {
            final body = Map<String, dynamic>.from(jsonDecode(request.body));
            if (body.containsKey('assigned_volunteer_id')) {
              assignmentWrites++;
              expect(body['status'], 'volunteer_assigned');
            }
            row.addAll(body);
          }
          return http.Response('{}', 200);
        }),
      );
    },
  );

  test(
    'failed assignment reaches caller and does not publish assigned case',
    () async {
      await http.runWithClient(
        () async {
          await expectLater(
            SosService.assignVolunteer(
              'failed-case',
              'failed-staff',
              'hosp_psg',
            ),
            throwsException,
          );
          expect(SosService.cachedLiveQueue, isEmpty);
        },
        () => MockClient((request) async {
          if (request.method == 'GET') {
            return http.Response(jsonEncode(request.url.path.endsWith('/sos_cases')
                ? [{'id': 'failed-case', 'status': 'triggered'}] : []), 200);
          }
          expect(request.method, 'PATCH');
          return http.Response('{"error":"Save failed"}', 500);
        }),
      );
    },
  );

  test('late pending poll cannot replace a confirmed assignment', () async {
    final row = <String, dynamic>{
      'id': 'race-case', 'status': 'triggered',
      'hospital_id': 'hosp_ganga', 'hospital_name': 'Ganga Hospital',
      'notes': 'Service: IP Service | Hospital: Ganga Hospital | Problem: Review',
    };
    final pollStarted = Completer<void>();
    final staleResponse = Completer<http.Response>();
    var reads = 0;
    await http.runWithClient(() async {
      await SosService.refreshLiveQueueNow();
      Api.invalidateCache();
      final pendingPoll = SosService.refreshLiveQueueNow();
      await pollStarted.future;
      final saved = await SosService.assignVolunteer('race-case', 'race-staff', 'hosp_ganga');
      expect(saved.currentStatus, 'volunteer_assigned');
      expect(saved.notes, contains('Service: IP Service'));
      staleResponse.complete(http.Response(jsonEncode([{
        'id': 'race-case', 'status': 'triggered', 'assigned_volunteer_id': null,
      }]), 200));
      await pendingPoll;
      expect(SosService.cachedLiveQueue.single.assignedVolunteerId, 'race-staff');
      expect(SosService.cachedLiveQueue.single.currentStatus, 'volunteer_assigned');
      // The stale HTTP response must not repopulate the API cache either.
      final fresh = await Api.get('/sos_cases');
      expect(fresh.single['assigned_volunteer_id'], 'race-staff');
    }, () => MockClient((request) async {
      if (request.method == 'GET' && request.url.path.endsWith('/sos_cases')) {
        if (++reads == 2) {
          pollStarted.complete();
          return staleResponse.future;
        }
        return http.Response(jsonEncode([row]), 200);
      }
      if (request.method == 'PATCH') row.addAll(Map<String, dynamic>.from(jsonDecode(request.body)));
      return http.Response(request.method == 'GET' ? '[]' : '{}', 200);
    }));
  });

  test('assignment opened without a dashboard cache preserves request notes', () async {
    final row = <String, dynamic>{
      'id': 'cold-case', 'status': 'triggered', 'hospital_id': 'hosp_ganga',
      'notes': 'Service: IP Service | Problem: Admission ⟦BEN|Test|9000000001|⟧',
    };
    await http.runWithClient(() async {
      final saved = await SosService.assignVolunteer('cold-case', 'cold-staff', 'hosp_ganga');
      expect(saved.notes, contains('Problem: Admission'));
      expect(saved.notes, contains('⟦BEN|Test|9000000001|⟧'));
    }, () => MockClient((request) async {
      if (request.method == 'PATCH') row.addAll(Map<String, dynamic>.from(jsonDecode(request.body)));
      return http.Response(jsonEncode(request.method == 'GET'
          ? (request.url.path.endsWith('/sos_cases') ? [row] : []) : {}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  });
}
