import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:abhayam_app/core/models.dart';
import 'package:abhayam_app/core/services.dart';
import 'package:abhayam_app/screens/secretary/case_appointment_widgets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Api.invalidateCache();
    SosService.clearRequests();
  });

  test('today uses appointment local calendar date, not request creation', () {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    SosCase at(DateTime? value) => SosCase.fromJson({
      'id': 'old-request',
      'triggered_at': '2020-01-01T00:00:00Z',
      'appointment_at': value?.toUtc().toIso8601String(),
    });
    expect(at(start).hasAppointmentOn(today), isTrue);
    expect(
      at(
        start.add(const Duration(hours: 23, minutes: 59)),
      ).hasAppointmentOn(today),
      isTrue,
    );
    expect(
      at(start.subtract(const Duration(minutes: 1))).hasAppointmentOn(today),
      isFalse,
    );
    expect(
      at(
        DateTime(today.year, today.month, today.day + 1),
      ).hasAppointmentOn(today),
      isFalse,
    );
    expect(at(null).hasAppointmentOn(today), isFalse);
    expect(
      SosCase.fromJson({
        'id': 'invalid',
        'appointment_at': 'invalid',
      }).appointmentAt,
      isNull,
    );
  });

  test(
    'assignment saves, publishes, preserves, reschedules and clears appointment',
    () async {
      final row = <String, dynamic>{
        'id': 'appointment-case',
        'status': 'triggered',
      };
      final patches = <Map<String, dynamic>>[];
      final appointment = DateTime.now().add(const Duration(days: 2));
      await http.runWithClient(
        () async {
          final saved = await SosService.assignVolunteer(
            'appointment-case',
            'staff',
            'hospital',
            appointmentAt: appointment,
            updateAppointment: true,
          );
          expect(saved.appointmentAt, appointment);
          expect(
            patches.single['appointment_at'],
            appointment.toUtc().toIso8601String(),
          );
          expect(patches.single['status'], 'volunteer_assigned');
          expect(SosService.cachedLiveQueue.single.appointmentAt, appointment);
          final preserved = await SosService.assignVolunteer(
            'appointment-case',
            'staff2',
            'hospital',
          );
          expect(preserved.appointmentAt, appointment);
          expect(patches.last.containsKey('appointment_at'), isFalse);
          final next = appointment.add(const Duration(days: 1));
          final rescheduled = await SosService.assignVolunteer(
            'appointment-case',
            'staff2',
            'hospital',
            appointmentAt: next,
            updateAppointment: true,
          );
          expect(rescheduled.appointmentAt, next);
          final cleared = await SosService.assignVolunteer(
            'appointment-case',
            'staff2',
            'hospital',
            updateAppointment: true,
          );
          expect(cleared.appointmentAt, isNull);
          expect(patches.last.containsKey('appointment_at'), isTrue);
          expect(patches.last['appointment_at'], isNull);
        },
        () => MockClient((request) async {
          if (request.method == 'PATCH' &&
              request.url.path.endsWith('/sos_cases')) {
            final patch = Map<String, dynamic>.from(jsonDecode(request.body));
            patches.add(patch);
            row.addAll(patch);
            return http.Response(jsonEncode(row), 200);
          }
          return http.Response(
            jsonEncode(
              request.method == 'GET'
                  ? (request.url.path.endsWith('/sos_cases') ? [row] : [])
                  : {},
            ),
            200,
          );
        }),
      );
    },
  );

  test(
    'rejects a server that ignores appointment instead of showing success',
    () async {
      final row = <String, dynamic>{'id': 'ignored', 'status': 'triggered'};
      await http.runWithClient(
        () async {
          await expectLater(
            SosService.assignVolunteer(
              'ignored',
              'staff',
              'hospital',
              appointmentAt: DateTime.now().add(const Duration(days: 1)),
              updateAppointment: true,
            ),
            throwsStateError,
          );
        },
        () => MockClient((request) async {
          if (request.method == 'PATCH') {
            row.addAll(
              Map<String, dynamic>.from(jsonDecode(request.body))
                ..remove('appointment_at'),
            );
            return http.Response(jsonEncode(row), 200);
          }
          return http.Response(
            jsonEncode(request.url.path.endsWith('/sos_cases') ? [row] : []),
            200,
          );
        }),
      );
    },
  );

  test('past appointment is rejected before any write', () async {
    await http.runWithClient(
      () async {
        await expectLater(
          SosService.assignVolunteer(
            'case',
            'staff',
            'hospital',
            appointmentAt: DateTime.now().subtract(const Duration(minutes: 1)),
            updateAppointment: true,
          ),
          throwsArgumentError,
        );
      },
      () => MockClient(
        (_) async => throw StateError('Unexpected network request'),
      ),
    );
  });

  for (final width in [320.0, 1440.0]) {
    testWidgets(
      'appointment controls select date/time, filter and clear at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final tomorrow = DateTime.now().add(const Duration(days: 1));
        DateTime? value = DateTime(
          tomorrow.year,
          tomorrow.month,
          tomorrow.day,
          10,
          30,
        );
        bool today = false;
        var edits = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => ListView(
                  children: [
                    AppointmentTodayFilter(
                      selected: today,
                      onChanged: (v) => setState(() => today = v),
                      onCustomDateChanged: (_) {},
                    ),
                    CaseAppointmentPicker(
                      value: value,
                      onChanged: (v) => setState(() {
                        value = v;
                        edits++;
                      }),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text("Today's appointments"));
        await tester.tap(find.text("Today's appointments"));
        await tester.pumpAndSettle();
        expect(today, isTrue);
        await tester.tap(find.byType(OutlinedButton));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(edits, 1);
        expect(
          value,
          DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 10, 30),
        );
        await tester.tap(find.text('Clear appointment'));
        await tester.pumpAndSettle();
        expect(value, isNull);
        expect(find.text('Choose date & time'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  test('updateCaseAppointment submits, confirms and clears appointment on case', () async {
    final row = <String, dynamic>{'id': 'submit-apt-case', 'status': 'triggered'};
    final patches = <Map<String, dynamic>>[];
    final aptTime = DateTime.now().add(const Duration(days: 1, hours: 2));

    await http.runWithClient(
      () async {
        final saved = await SosService.updateCaseAppointment('submit-apt-case', aptTime);
        expect(saved.appointmentAt, aptTime);
        expect(patches.single['appointment_at'], aptTime.toUtc().toIso8601String());

        // Clear appointment
        final cleared = await SosService.updateCaseAppointment('submit-apt-case', null);
        expect(cleared.appointmentAt, isNull);
        expect(patches.last['appointment_at'], isNull);
      },
      () => MockClient((request) async {
        if (request.method == 'PATCH' && request.url.path.endsWith('/sos_cases')) {
          final patch = Map<String, dynamic>.from(jsonDecode(request.body));
          patches.add(patch);
          row.addAll(patch);
          return http.Response(jsonEncode(row), 200);
        }
        return http.Response(
          jsonEncode(request.method == 'GET' ? [row] : {}),
          200,
        );
      }),
    );
  });
}
