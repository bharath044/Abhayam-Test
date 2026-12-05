import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:abhayam_app/core/models.dart';
import 'package:abhayam_app/core/services.dart';
import 'package:abhayam_app/core/widgets.dart';
import 'package:abhayam_app/screens/case_detail_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Use Flutter's bundled proportional font for full-screen mobile tests.
    var directory = File(Platform.resolvedExecutable).parent;
    while (!Directory('${directory.path}/material_fonts').existsSync()) {
      if (directory.parent.path == directory.path) {
        throw StateError('Flutter bundled test font was not found');
      }
      directory = directory.parent;
    }
    final loader = FontLoader('ScrollTestFont')..addFont(Future.value(ByteData.sublistView(
      File('${directory.path}/material_fonts/roboto-regular.ttf').readAsBytesSync(),
    )));
    await loader.load();
  });
  for (final viewport in [const Size(390, 844), const Size(1440, 900)]) {
    testWidgets('polling preserves Live Progress scroll at $viewport', (tester) async {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      Api.invalidateCache();
      final row = <String, dynamic>{
        'id': 'scroll-case', 'case_number': 'REQ-2026-2134',
        'beneficiary_id': 'scroll-ben', 'beneficiary_name': 'Test Beneficiary',
        'status': 'volunteer_assigned', 'assigned_volunteer_id': 'scroll-staff',
        'assigned_staff_name': 'Test Staff', 'hospital_name': 'Test Hospital',
        'notes': 'Service: OP Service | Problem: Review',
        'triggered_at': '2026-09-15T06:00:00Z',
      };
      var events = List.generate(12, (i) => <String, dynamic>{
        'id': 'event-$i', 'case_id': 'scroll-case', 'status': 'volunteer_assigned',
        'note': 'Progress entry $i with information about this service request.',
        'created_at': DateTime(2026, 9, 15, 6, i).toIso8601String(),
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          theme: ThemeData(fontFamily: 'ScrollTestFont'),
          home: CaseDetailScreen(sosCase: SosCase.fromJson(row)),
        ));
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final listFinder = find.descendant(of: find.byType(CaseDetailScreen), matching: find.byType(ListView)).first;
        final controller = tester.widget<ListView>(listFinder).controller!;
        controller.jumpTo(controller.position.maxScrollExtent - 80);
        await tester.pump();
        final before = controller.offset;
        final timelineElement = tester.element(find.byType(StatusTimeline));
        expect(before, greaterThan(300));

        // Check every frame around repeated polls, including the slow history
        // response. No manual refresh or scroll correction is performed.
        for (var i = 0; i < 100; i++) {
          if (i == 45) {
            row['status'] = 'under_treatment';
            events = [...events, {
              'id': 'new-event', 'case_id': 'scroll-case', 'status': 'under_treatment',
              'note': 'New progress received automatically',
              'created_at': '2026-09-15T07:00:00Z',
            }];
            Api.invalidateCache();
          }
          await tester.pump(const Duration(milliseconds: 100));
          expect(controller.offset, closeTo(before, 1), reason: 'Scroll moved on frame $i');
          expect(tester.element(find.byType(StatusTimeline)), same(timelineElement),
              reason: 'Background refresh recreated Live Progress');
          expect(tester.takeException(), isNull);
        }
        expect(find.descendant(of: find.byType(StatusTimeline),
            matching: find.text('New progress received automatically')), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 5));
      }, () => MockClient((request) async {
        Object data = [];
        if (request.url.path.endsWith('/sos_cases')) data = [row];
        if (request.url.path.endsWith('/case_updates')) {
          data = List.of(events);
          await Future<void>.delayed(const Duration(milliseconds: 600));
        }
        return http.Response(jsonEncode(data), 200);
      }));
    });
  }
}
