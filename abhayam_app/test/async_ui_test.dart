import 'dart:async';
import 'package:abhayam_app/core/async_ui.dart';
import 'package:abhayam_app/core/case_stream_builder.dart';
import 'package:abhayam_app/core/models.dart';
import 'package:abhayam_app/core/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Tabs load on first visit and retain form state on return', (tester) async {
    var index = 0;
    late StateSetter change;
    var secondBuilds = 0;
    await tester.pumpWidget(MaterialApp(home: StatefulBuilder(
      builder: (context, setState) {
        change = setState;
        return Scaffold(body: AppTabStack(index: index, children: [
          const TextField(),
          Builder(builder: (_) { secondBuilds++; return const Text('Second'); }),
        ]));
      },
    )));
    expect(secondBuilds, 0);
    await tester.enterText(find.byType(TextField), 'Keep my input');
    change(() => index = 1);
    await tester.pumpAndSettle();
    expect(find.text('Second'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    change(() => index = 0);
    await tester.pumpAndSettle();
    expect(find.text('Keep my input'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reduced motion keeps a visible static loading indicator', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MediaQuery(
      data: MediaQueryData(disableAnimations: true),
      child: AppLoadingState(label: 'Loading requests…'),
    )));
    await tester.pumpAndSettle();
    expect(tester.widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator)).value, 0.75);
    expect(find.text('Loading requests…'), findsOneWidget);
  });

  testWidgets('First-load failure is not an empty request list', (tester) async {
    final controller = StreamController<List<SosCase>>();
    SosService.liveQueueReady.value = null;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: CaseStreamBuilder(
      stream: controller.stream,
      initialData: const [],
      builder: (_, snapshot) => Text('Loaded ${snapshot.data!.length} requests'),
    ))));
    expect(find.text('Loading requests…'), findsOneWidget);
    expect(find.text('Loaded 0 requests'), findsNothing);
    SosService.liveQueueReady.value = false;
    await tester.pump();
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Loaded 0 requests'), findsNothing);
    controller.add([]);
    SosService.liveQueueReady.value = true;
    await tester.pump();
    expect(find.text('Loaded 0 requests'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    unawaited(controller.close());
    await tester.pump();
    SosService.liveQueueReady.value = null;
  });
}
