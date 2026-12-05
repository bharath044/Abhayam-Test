import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

// Unga app main file
import 'package:abhayam_app/main.dart' as app;

void main() {
  // Integration test binding initialize panrom
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Abhayam App launch smoke test', (WidgetTester tester) async {
    // 1. App-ai launch panrom
    app.main();

    // 2. Firebase, background services matrum animations settle aaga 3 seconds wait panrom
    await tester.pumpAndSettle(const Duration(seconds: 3));

    // 3. App successfully open aagirukku nu log panrom
    print('-----------------------------------------');
    print('Abhayam App launched successfully!');
    print('-----------------------------------------');
  });
}