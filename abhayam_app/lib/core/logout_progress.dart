import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'async_ui.dart';
import 'services.dart';

bool _logoutPending = false;

/// Android-only progress for explicit logout actions across every role.
/// The caller retains its existing navigation after a successful sign-out.
Future<bool> logoutWithProgress(
  BuildContext context, {
  Future<void> Function()? beforeLogout,
}) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    await beforeLogout?.call();
    await AuthService.signOut();
    return true;
  }
  if (_logoutPending || !context.mounted) return false;
  _logoutPending = true;
  final navigator = Navigator.of(context, rootNavigator: true);
  final progressRoute = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [AppLoadingState(label: 'Logging out…')],
        ),
      ),
    ),
  );
  try {
    navigator.push(progressRoute);
    // Paint feedback before waiting on device cleanup and session sign-out.
    await WidgetsBinding.instance.endOfFrame;
    await beforeLogout?.call();
    await AuthService.signOut();
    return true;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Could not log out. Please try again.'),
      ));
    }
    return false;
  } finally {
    if (navigator.mounted && progressRoute.isActive) {
      navigator.removeRoute(progressRoute);
    }
    _logoutPending = false;
  }
}
