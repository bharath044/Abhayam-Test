import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Scrollbar with shared controller', (tester) async {
    final ctrl = ScrollController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 300,
            child: Scrollbar(
              controller: ctrl,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: ctrl,
                child: Column(
                  children: List.generate(50, (i) => Text('Item ')),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final e = tester.takeException();
    print('Exception with shared controller: ' + e.toString());
    expect(e, isNull);
  });
}
