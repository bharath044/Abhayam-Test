import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Detail routes pop normally. Dashboard tabs return home before Android exit.
class DashboardBackScope extends StatefulWidget {
  final bool isHome;
  final VoidCallback onBackToHome;
  final Widget child;

  const DashboardBackScope({
    super.key,
    required this.isHome,
    required this.onBackToHome,
    required this.child,
  });

  @override
  State<DashboardBackScope> createState() => _DashboardBackScopeState();
}

class _DashboardBackScopeState extends State<DashboardBackScope> {
  bool _confirmingExit = false;
  bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> _handleBack(bool didPop, Object? result) async {
    if (didPop || _confirmingExit || ModalRoute.of(context)?.isCurrent != true) return;
    // Scaffold drawers use local route history rather than a separate page.
    if (ModalRoute.of(context)?.willHandlePopInternally == true) {
      Navigator.of(context).pop();
      return;
    }
    if (!widget.isHome) {
      widget.onBackToHome();
      return;
    }
    if (!_android) return;
    _confirmingExit = true;
    try {
      final exit = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Exit ABHAYAM?'),
          content: const Text('Do you want to close the app?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Exit'),
            ),
          ],
        ),
      );
      if (exit == true && mounted) await SystemNavigator.pop();
    } finally {
      _confirmingExit = false;
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: widget.isHome && !_android,
    onPopInvokedWithResult: _handleBack,
    child: widget.child,
  );
}
