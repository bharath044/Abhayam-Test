import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abhayam_app/screens/awaiting_allocation_banner.dart';

void main() {
  for (final viewport in [
    const Size(1920, 900),
    const Size(1536, 720),
    const Size(1280, 720),
  ]) {
    for (final scale in [1.0, 1.25, 1.5]) {
      testWidgets('desktop details footer $viewport text scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              elevatedButtonTheme: ElevatedButtonThemeData(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
              ),
            ),
            home: Scaffold(
              appBar: AppBar(title: const Text('Request details')),
              body: MediaQuery(
                data: MediaQueryData(
                  size: viewport,
                  textScaler: TextScaler.linear(scale),
                ),
                // Match CaseDetailScreen's header, expanded timeline and footer.
                child: Column(
                  children: [
                    const SizedBox(height: 170),
                    const Expanded(
                      child: SizedBox(
                        key: Key('timeline'),
                        width: double.infinity,
                      ),
                    ),
                    SafeArea(
                      top: false,
                      child: Container(
                        width: double.infinity,
                        alignment: Alignment.center,
                        child: Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(maxWidth: 680),
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: AwaitingAllocationBanner(
                                  onAssign: () {},
                                ),
                              ),
                              const SizedBox(
                                height: 36,
                                child: Text('Request actions'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final title = find.text('Awaiting Coordinator Allocation');
        expect(tester.getSize(title).width, greaterThan(550));
        expect(tester.getSize(title).height, lessThan(60));
        expect(
          tester.getSize(find.byType(AwaitingAllocationBanner)).height,
          lessThan(200),
        );
        expect(
          tester.getSize(find.byKey(const Key('timeline'))).height,
          greaterThan(200),
        );
        expect(
          tester.getBottomRight(find.byType(ElevatedButton)).dy,
          lessThan(viewport.height),
        );
      });
    }
  }

  for (final width in [288.0, 358.0, 448.0, 648.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final coordinator in [true, false]) {
        testWidgets(
          'allocation width=$width scale=$scale coordinator=$coordinator',
          (tester) async {
            tester.view.physicalSize = const Size(1000, 1000);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            var assignments = 0;
            await tester.pumpWidget(
              MaterialApp(
                // Reproduce the app's full-width button theme (the regression).
                theme: ThemeData(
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
                      alignment: Alignment.topCenter,
                      child: SizedBox(
                        width: width,
                        child: AwaitingAllocationBanner(
                          onAssign: coordinator ? () => assignments++ : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            expect(tester.takeException(), isNull);
            final title = find.text('Awaiting Coordinator Allocation');
            expect(tester.getSize(title).width, greaterThan(200));
            expect(
              tester.getSize(find.byType(AwaitingAllocationBanner)).height,
              // The square-glyph test font wraps more than the app's Poppins.
              // Allow accessible text wrapping while rejecting a tall column
              // of individual characters (also guarded by title width above).
              lessThan(scale == 1 ? 250 : 600),
            );
            if (coordinator) {
              final button = find.byType(ElevatedButton);
              expect(
                tester.getTopLeft(button).dy,
                greaterThan(tester.getBottomLeft(title).dy),
              );
              if (width >= 600 && scale == 1) {
                expect(
                  tester.getSize(find.byType(AwaitingAllocationBanner)).height,
                  // Desktop now includes a dedicated action row.
                  lessThan(150),
                );
              }
              await tester.tap(button);
              expect(assignments, 1);
            } else {
              expect(find.byType(ElevatedButton), findsNothing);
            }
          },
        );
      }
    }
  }
}
