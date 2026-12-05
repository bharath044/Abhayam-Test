import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abhayam_app/screens/secretary/pending_other_services_banner.dart';

void main() {
  for (final width in [320.0, 390.0, 480.0, 950.0, 1200.0, 1400.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('banner fits width $width at text scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var opened = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: width,
                    child: PendingOtherServicesBanner(
                      count: 1,
                      onOpen: () => opened++,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(PendingOtherServicesBanner)).height,
          // Flutter's test font uses wide square glyphs; allow its extra
          // wrapping while rejecting the screen-filling vertical banner.
          lessThan(scale == 1 ? 250 : 600),
        );
        final title = find.text('1 Other Service Request Pending Action');
        expect(tester.getSize(title).width, greaterThan(200));
        if (width >= 950 && scale == 1) {
          expect(tester.getSize(title).height, lessThan(40));
          expect(
            tester.getSize(find.byType(PendingOtherServicesBanner)).height,
            lessThan(110),
          );
          expect(tester.getTopLeft(find.text('Open Hub')).dx,
              greaterThan(tester.getTopRight(title).dx));
        }
        await tester.tap(find.text('Open Hub'));
        expect(opened, 1);
        await tester.tap(title);
        expect(opened, 2);
      });
    }
  }
}
