import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abhayam_app/screens/other_service_actions.dart';

void main() {
  for (final width in [280.0, 320.0, 440.0, 680.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final assigned in [false, true]) {
        testWidgets(
          'service actions width=$width scale=$scale assigned=$assigned',
          (tester) async {
            tester.view.physicalSize = const Size(1000, 1000);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            final tapped = <String>[];
            await tester.pumpWidget(
              MaterialApp(
                theme: ThemeData(
                  outlinedButtonTheme: OutlinedButtonThemeData(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(42),
                    ),
                  ),
                  elevatedButtonTheme: ElevatedButtonThemeData(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                    ),
                  ),
                ),
                home: Scaffold(
                  body: MediaQuery(
                    data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                        width: width,
                        child: OtherServiceActions(
                          isClosed: false,
                          isAssigned: assigned,
                          onCall: () => tapped.add('call'),
                          onAssign: () => tapped.add('assign'),
                          onDrop: () => tapped.add('drop'),
                          onComplete: () => tapped.add('complete'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            expect(tester.takeException(), isNull);
            final buttons = [
              find.widgetWithText(OutlinedButton, 'Call'),
              find.widgetWithText(
                OutlinedButton,
                assigned ? 'Reassign' : 'Assign FE',
              ),
              find.widgetWithText(OutlinedButton, 'Drop'),
              find.widgetWithText(ElevatedButton, 'Complete'),
            ];
            final expectedSize = tester.getSize(buttons.first);
            for (final button in buttons) {
              expect(tester.getSize(button), expectedSize);
              final label = find
                  .descendant(of: button, matching: find.byType(RichText))
                  .last;
              expect(
                tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
                isFalse,
              );
              await tester.tap(button);
            }
            expect(tapped, ['call', 'assign', 'drop', 'complete']);
            if (scale == 1 && (width == 320 || width == 440)) {
              expect(
                tester.getTopLeft(buttons[0]).dy,
                tester.getTopLeft(buttons[1]).dy,
              );
              expect(
                tester.getTopLeft(buttons[2]).dy,
                tester.getTopLeft(buttons[3]).dy,
              );
              expect(
                tester.getTopLeft(buttons[2]).dy,
                greaterThan(tester.getBottomLeft(buttons[0]).dy),
              );
            }
          },
        );
      }
    }
  }

  testWidgets('closed service shows only Call', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OtherServiceActions(
            isClosed: true,
            isAssigned: false,
            onCall: () {},
            onAssign: () => fail('Closed request assigned'),
            onDrop: () => fail('Closed request dropped'),
            onComplete: () => fail('Closed request completed again'),
          ),
        ),
      ),
    );
    expect(find.byType(OutlinedButton), findsOneWidget);
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.text('Call'), findsOneWidget);
  });
}
