import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme.dart';

/// Responsive actions for the scrollable Other Services details sheet.
class OtherServiceActions extends StatelessWidget {
  final bool isClosed;
  final bool isAssigned;
  final VoidCallback? onCall;
  final VoidCallback onAssign, onDrop, onComplete;
  final VoidCallback? onReopen;

  const OtherServiceActions({
    super.key,
    required this.isClosed,
    required this.isAssigned,
    this.onCall,
    required this.onAssign,
    required this.onDrop,
    required this.onComplete,
    this.onReopen,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final scaler = MediaQuery.textScalerOf(context);
        final minWidth = 152 * math.max(1, scaler.scale(12.5) / 12.5);
        final int activeBtns = isClosed
            ? (1 + (onCall != null ? 1 : 0) + (onReopen != null ? 1 : 0))
            : (3 + (onCall != null ? 1 : 0));
        final columns = constraints.maxWidth >= minWidth * activeBtns + gap * (activeBtns - 1)
            ? activeBtns
            : constraints.maxWidth >= minWidth * 2 + gap
            ? 2
            : 1;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        final height = math.max(48.0, scaler.scale(12.5) * 1.3 + 24);

        Widget action(
          String label,
          IconData icon,
          Color color,
          VoidCallback onPressed, {
          bool filled = false,
        }) {
          final style = ButtonStyle(
            // Override the global full-width minimum inside each grid cell.
            minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            ),
            foregroundColor: WidgetStatePropertyAll(
              filled ? Colors.white : color,
            ),
            backgroundColor: WidgetStatePropertyAll(
              filled ? color : Colors.white,
            ),
            side: WidgetStatePropertyAll(BorderSide(color: color)),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            textStyle: const WidgetStatePropertyAll(
              TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
            visualDensity: VisualDensity.standard,
          );
          final text = Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
          return SizedBox(
            width: width,
            height: height,
            child: filled
                ? ElevatedButton.icon(
                    onPressed: onPressed,
                    style: style,
                    icon: Icon(icon, size: 16),
                    label: text,
                  )
                : OutlinedButton.icon(
                    onPressed: onPressed,
                    style: style,
                    icon: Icon(icon, size: 16),
                    label: text,
                  ),
          );
        }

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            if (onCall != null)
              action('Call', Icons.phone_rounded, AppColors.green, onCall!),
            if (!isClosed) ...[
              action(
                'View / Update',
                Icons.description_outlined,
                AppColors.navy,
                onAssign,
              ),
              action('Drop', Icons.cancel_outlined, AppColors.red, onDrop),
              action(
                'Complete',
                Icons.check_circle_rounded,
                const Color(0xFF0D9488),
                onComplete,
                filled: true,
              ),
            ] else ...[
              action(
                'View Details',
                Icons.visibility_outlined,
                AppColors.navy,
                onAssign,
              ),
              if (onReopen != null)
                action(
                  'Reopen Request',
                  Icons.replay_rounded,
                  const Color(0xFF2563EB),
                  onReopen!,
                  filled: true,
                ),
            ],
          ],
        );
      },
    );
  }
}
