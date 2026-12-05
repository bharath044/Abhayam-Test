import 'dart:async';
import 'package:abhayam_app/core/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Auth logout waits for push detachment before allowing the next login', () async {
    SharedPreferences.setMockInitialValues({});
    final detachStarted = Completer<void>();
    final detached = Completer<void>();
    supa.auth.beforeSignOut = () async {
      detachStarted.complete();
      await detached.future;
    };
    var completed = false;
    final logout = AuthService.signOut().then((_) => completed = true);
    try {
      await detachStarted.future;
      await Future<void>.delayed(Duration.zero);
      expect(completed, isFalse,
        reason: 'A delayed logout would clear the next login token');
    } finally {
      detached.complete();
      await logout;
      supa.auth.beforeSignOut = null;
    }
    expect(completed, isTrue);
  });
}
