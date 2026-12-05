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
import 'package:abhayam_app/screens/secretary/coordinator_teleconsult_tab.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    var dir = File(Platform.resolvedExecutable).parent;
    while (!Directory('${dir.path}/material_fonts').existsSync()) {
      if (dir.parent.path == dir.path) throw StateError('Missing Flutter test font');
      dir = dir.parent;
    }
    await (FontLoader('LayoutTest')..addFont(Future.value(ByteData.sublistView(
      File('${dir.path}/material_fonts/roboto-regular.ttf').readAsBytesSync())))).load();
  });
  for (final size in [const Size(320, 740), const Size(440, 844), const Size(1440, 900), const Size(844, 390)]) {
    testWidgets('teleconsult card and pending detail at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(TeleConsultationService.stopPolling);
      SharedPreferences.setMockInitialValues({});
      Api.invalidateCache();
      final row = {
        'id':'layout-tele', 'appointment_number':'TC-2026-5156', 'status':'pending',
        'beneficiary_id':'layout-beneficiary', 'beneficiary_name':'Test Patient',
        'beneficiary_phone':'9000000000', 'beneficiary_age':95, 'beneficiary_blood_group':'O+ve',
        'reason':'Lab & Blood Tests, Doctor Consultation, Specialist Doctor Opinion. Neuro and kidney issue.',
        'created_at':'2026-09-22T12:00:00Z',
      };
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(theme: ThemeData(
          fontFamily:'LayoutTest',
          elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(minimumSize:const Size.fromHeight(44))),
          outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize:const Size.fromHeight(42))),
        ), home: Scaffold(body: CoordinatorTeleConsultTab(profile: Profile.fromJson({
          'id':'coordinator', 'full_name':'Coordinator', 'role':'coordinator',
        })))));
        for (var i=0;i<20;i++) { await tester.pump(const Duration(milliseconds:100)); }
        expect(tester.takeException(),isNull);
        final assign=find.widgetWithText(ElevatedButton,'Assign Doctor & Slot');
        await tester.ensureVisible(assign);
        await tester.pump();
        expect(assign.hitTestable(),findsOneWidget);
        final card=find.ancestor(of:assign,matching:find.byType(Container)).first;
        expect(tester.getSize(card).height,lessThan(380),reason:'No giant blank request card');
        await tester.tap(assign);
        for (var i=0;i<15;i++) { await tester.pump(const Duration(milliseconds:100)); }
        expect(tester.takeException(),isNull);
        expect(find.text('Select a Slot Above').hitTestable(),findsOneWidget);
        expect(find.widgetWithText(OutlinedButton,'Cancel').hitTestable(),findsOneWidget);
        final body=find.descendant(of:find.byType(Dialog),matching:find.byType(SingleChildScrollView)).first;
        final controller=tester.widget<SingleChildScrollView>(body).controller!;
        expect(controller.position.viewportDimension,greaterThan(75));
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pump();
        expect(tester.takeException(),isNull);
        expect(find.text('Select a Slot Above').hitTestable(),findsOneWidget);
        await tester.tap(find.widgetWithText(OutlinedButton,'Cancel').hitTestable());
        await tester.pumpAndSettle();
        expect(find.byType(Dialog),findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        TeleConsultationService.stopPolling();
        await tester.pump(const Duration(seconds:4));
      },()=>MockClient((request) async => http.Response(jsonEncode(
        request.url.path.endsWith('/tele_consultations') ? [row] : []),200)));
    });
  }
}
