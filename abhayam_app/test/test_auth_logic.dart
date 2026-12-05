import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:abhayam_app/core/services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test('Test AuthService.signIn fallback for 5555555555', () async {
    print('Testing AuthService.signIn with 5555555555...');
    await AuthService.signIn('5555555555', '123456');
    final p = await AuthService.myProfile();
    print('SUCCESS! Logged in as: ${p?.fullName}, Role: ${p?.role}, Phone: ${p?.phone}');
    expect(p, isNotNull);
    expect(p?.role, equals('beneficiary'));
  });
}
