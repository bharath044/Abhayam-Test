import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'theme.dart';

enum PopupType { success, error, warning, info }

/// Universal attractive modal popup alert for Abhayam.
/// Replaces full-width bottom SnackBars and ensures all notifications
/// appear in front of any active dialog/screen.
class AppPopup {
  static Future<void> showSuccess(
    BuildContext context, {
    String? title,
    required String message,
    String actionLabel = 'OK',
    Duration? autoDismiss = const Duration(milliseconds: 3200),
    VoidCallback? onDismiss,
  }) {
    return _show(
      context,
      type: PopupType.success,
      title: title ?? 'Success',
      message: message,
      actionLabel: actionLabel,
      autoDismiss: autoDismiss,
      onDismiss: onDismiss,
    );
  }

  static Future<void> showError(
    BuildContext context, {
    String? title,
    required String message,
    String actionLabel = 'OK',
    Duration? autoDismiss = const Duration(milliseconds: 4000),
    VoidCallback? onDismiss,
  }) {
    return _show(
      context,
      type: PopupType.error,
      title: title ?? 'Error',
      message: message,
      actionLabel: actionLabel,
      autoDismiss: autoDismiss,
      onDismiss: onDismiss,
    );
  }

  static Future<void> showWarning(
    BuildContext context, {
    String? title,
    required String message,
    String actionLabel = 'OK',
    Duration? autoDismiss = const Duration(milliseconds: 3500),
    VoidCallback? onDismiss,
  }) {
    return _show(
      context,
      type: PopupType.warning,
      title: title ?? 'Attention',
      message: message,
      actionLabel: actionLabel,
      autoDismiss: autoDismiss,
      onDismiss: onDismiss,
    );
  }

  static Future<void> showInfo(
    BuildContext context, {
    String? title,
    required String message,
    String actionLabel = 'OK',
    Duration? autoDismiss = const Duration(milliseconds: 3200),
    VoidCallback? onDismiss,
  }) {
    return _show(
      context,
      type: PopupType.info,
      title: title ?? 'Information',
      message: message,
      actionLabel: actionLabel,
      autoDismiss: autoDismiss,
      onDismiss: onDismiss,
    );
  }

  static Future<void> _show(
    BuildContext context, {
    required PopupType type,
    required String title,
    required String message,
    required String actionLabel,
    Duration? autoDismiss,
    VoidCallback? onDismiss,
  }) async {
    if (!context.mounted) return;

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withOpacity(0.42),
      useRootNavigator: true,
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (dialogCtx, anim1, anim2) {
        return _PopupDialogContent(
          type: type,
          title: title,
          message: message,
          actionLabel: actionLabel,
          autoDismiss: autoDismiss,
          onDismiss: onDismiss,
        );
      },
      transitionBuilder: (dialogCtx, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
        return ScaleTransition(
          scale: Tween<double>(begin: 0.82, end: 1.0).animate(curved),
          child: FadeTransition(
            opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
            child: child,
          ),
        );
      },
    );
  }
}

class _PopupDialogContent extends StatefulWidget {
  final PopupType type;
  final String title;
  final String message;
  final String actionLabel;
  final Duration? autoDismiss;
  final VoidCallback? onDismiss;

  const _PopupDialogContent({
    required this.type,
    required this.title,
    required this.message,
    required this.actionLabel,
    this.autoDismiss,
    this.onDismiss,
  });

  @override
  State<_PopupDialogContent> createState() => _PopupDialogContentState();
}

class _PopupDialogContentState extends State<_PopupDialogContent> {
  Timer? _dismissTimer;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoDismiss != null) {
      _dismissTimer = Timer(widget.autoDismiss!, () {
        _closeDialog();
      });
    }
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    super.dispose();
  }

  void _closeDialog() {
    if (_dismissed) return;
    _dismissed = true;
    _dismissTimer?.cancel();
    if (mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      widget.onDismiss?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    Color primaryColor;
    Color lightBg;
    Color borderColor;
    IconData iconData;

    switch (widget.type) {
      case PopupType.success:
        primaryColor = const Color(0xFF16A34A);
        lightBg = const Color(0xFFDCFCE7);
        borderColor = const Color(0xFF86EFAC);
        iconData = Icons.check_circle_rounded;
        break;
      case PopupType.error:
        primaryColor = const Color(0xFFDC2626);
        lightBg = const Color(0xFFFEE2E2);
        borderColor = const Color(0xFFFCA5A5);
        iconData = Icons.error_outline_rounded;
        break;
      case PopupType.warning:
        primaryColor = const Color(0xFFD97706);
        lightBg = const Color(0xFFFEF3C7);
        borderColor = const Color(0xFFFCD34D);
        iconData = Icons.warning_amber_rounded;
        break;
      case PopupType.info:
        primaryColor = const Color(0xFF2563EB);
        lightBg = const Color(0xFFDBEAFE);
        borderColor = const Color(0xFF93C5FD);
        iconData = Icons.info_outline_rounded;
        break;
    }

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 380,
          margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: borderColor.withOpacity(0.7), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: primaryColor.withOpacity(0.18),
                blurRadius: 32,
                offset: const Offset(0, 10),
              ),
              BoxShadow(
                color: Colors.black.withOpacity(0.10),
                blurRadius: 18,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            children: [
              // Subtle top background accent band
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 6,
                child: Container(
                  decoration: BoxDecoration(
                    color: primaryColor,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(20),
                      topRight: Radius.circular(20),
                    ),
                  ),
                ),
              ),
              // Close X button top right
              Positioned(
                top: 10,
                right: 10,
                child: IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.textGrey),
                  splashRadius: 18,
                  onPressed: _closeDialog,
                  tooltip: 'Close',
                ),
              ),
              // Main content
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Dual-ring icon badge
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: lightBg,
                        shape: BoxShape.circle,
                        border: Border.all(color: borderColor, width: 2),
                      ),
                      child: Center(
                        child: Icon(iconData, size: 38, color: primaryColor),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Title
                    Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Message
                    Flexible(
                      child: Text(
                        widget.message,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          fontSize: 13.8,
                          height: 1.45,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF374151),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    // Action button
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _closeDialog,
                        child: Text(
                          widget.actionLabel,
                          style: GoogleFonts.poppins(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
