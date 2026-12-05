import 'package:flutter/material.dart';
import 'async_ui.dart';
import 'models.dart';
import 'services.dart';

/// An empty cache is not an empty server response. Keep the subscription alive
/// while showing first-load progress, and keep existing data during refreshes.
class CaseStreamBuilder extends StatelessWidget {
  const CaseStreamBuilder({super.key, required this.stream,
    this.initialData, required this.builder});
  final Stream<List<SosCase>> stream;
  final List<SosCase>? initialData;
  final AsyncWidgetBuilder<List<SosCase>> builder;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<SosCase>>(
    stream: stream,
    initialData: initialData,
    builder: (context, snapshot) => ValueListenableBuilder<bool?>(
      valueListenable: SosService.liveQueueReady,
      builder: (context, ready, _) {
        if (ready != true && (snapshot.data?.isEmpty ?? true)) {
          if (ready == false) {
            return Center(child: Padding(padding: const EdgeInsets.all(16),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Unable to load requests. Please try again.',
                  textAlign: TextAlign.center),
                TextButton(onPressed: () {
                  SosService.liveQueueReady.value = null;
                  SosService.refreshLiveQueueNow();
                }, child: const Text('Retry')),
              ]),
            ));
          }
          return const AppLoadingState(label: 'Loading requests…');
        }
        return builder(context, snapshot);
      },
    ),
  );
}
