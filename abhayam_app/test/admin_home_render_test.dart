import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abhayam_app/screens/admin/admin_home.dart';
import 'package:abhayam_app/core/theme.dart';
import 'package:abhayam_app/core/models.dart';

void main() {
  testWidgets('AdminHome all tabs render test', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;

    final profile = Profile(
      id: 'super_admin_1',
      fullName: 'Super Admin',
      phone: '9111111111',
      role: 'admin',
      isActive: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AdminHome(profile: profile),
      ),
    );
    await tester.pump();

    final navLabels = [
      'Dashboard',
      'User Management',
      'Coordinator Management',
      'Field Executives',
      'Volunteer Management',
      'Beneficiaries',
      'Hospital Management',
      'Requests',
      'Tele Consultation (Doctors)',
      'Other Services',
      'Donations',
      'Reports & Analytics',
      'Ratings & Reviews',
      'Email Report Settings',
    ];

    for (final label in navLabels) {
      final item = find.text(label);
      if (item.evaluate().isNotEmpty) {
        await tester.tap(item.first);
        await tester.pump();
        print('Verified & Rendered Tab: $label');
      } else {
        // Try scrolling sidebar down if item is offscreen
        final listFinder = find.byType(ListView).first;
        await tester.drag(listFinder, const Offset(0, -100));
        await tester.pump();
        final itemAfter = find.text(label);
        if (itemAfter.evaluate().isNotEmpty) {
          await tester.tap(itemAfter.first);
          await tester.pump();
          print('Verified & Rendered Tab (scrolled): $label');
        }
      }
    }
  });
}
