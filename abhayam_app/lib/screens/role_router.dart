import '../core/async_ui.dart';
import 'package:flutter/material.dart';
import '../core/services.dart';
import '../core/models.dart';
import 'admin/admin_home.dart';
import 'login_screen.dart';
import 'beneficiary/beneficiary_home.dart';
import 'secretary/secretary_home.dart';
import 'volunteer/volunteer_home.dart';
import 'nominee/nominee_home.dart';
import 'doctor/doctor_home.dart';

import '../core/theme.dart';
import '../core/push_service.dart';

/// One entry point, four destinations — routes the logged-in user
/// to their role dashboard.
class RoleRouter extends StatefulWidget {
  const RoleRouter({super.key});

  @override
  State<RoleRouter> createState() => _RoleRouterState();
}

class _RoleRouterState extends State<RoleRouter> {
  late Future<Profile?> _profile = AuthService.myProfile();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Profile?>(
      future: _profile,
      builder: (context, snap) {
        Widget child;
        if (snap.connectionState != ConnectionState.done) {
          child = Scaffold(
            key: const ValueKey('router_loading'),
            backgroundColor: Colors.white,
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset('assets/images/logo.png', width: 90, height: 90),
                  const SizedBox(height: 24),
                  const AppProgressIndicator(color: AppColors.navy, strokeWidth: 3),
                  const SizedBox(height: 16),
                  const Text('Loading your dashboard...', style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.bold, fontSize: 14)),
                ],
              ),
            ),
          );
        } else if (snap.hasError) {
          child = Scaffold(body: Center(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Unable to load your dashboard.'),
              TextButton(onPressed: () => setState(() {
                _profile = AuthService.myProfile();
              }), child: const Text('Retry')),
            ],
          )));
        } else if (snap.data == null) {
          child = const LoginScreen(key: ValueKey('router_login'));
        } else {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            PushService.instance.navigationReady();
          });
          final p = snap.data!;
          final role = p.role.toLowerCase().trim();
          Widget home;
          switch (role) {
            case 'secretary':
            case 'coordinator':
              home = SecretaryHome(profile: p);
              break;
            case 'admin':
            case 'super_admin':
              home = AdminHome(profile: p);
              break;
            case 'volunteer':
            case 'field_executive':
            case 'field_exec':
            case 'staff':
              home = VolunteerHome(profile: p);
              break;
            case 'nominee':
              home = NomineeHome(profile: p);
              break;
            case 'doctor':
            case 'teleconsultant':
            case 'tele_doctor':
              home = DoctorHome(profile: p);
              break;
            default:
              // Extra safety: if name contains "(Nominee" suffix, treat as nominee (view-only)
              if (p.fullName.contains('(Nominee') || role.contains('nominee')) {
                home = NomineeHome(profile: p);
              } else {
                home = BeneficiaryHome(profile: p);
              }
          }
          child = KeyedSubtree(
            key: ValueKey('home_${p.id}_$role'),
            child: home,
          );
        }

        return AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero : const Duration(milliseconds: 220),
          switchInCurve: Curves.easeInOutCubic,
          switchOutCurve: Curves.easeInOutCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.98, end: 1.0).animate(animation),
              child: child,
            ),
          ),
          child: child,
        );
      },
    );
  }
}
