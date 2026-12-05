import 'package:flutter/material.dart';

/// One bounded, accessible progress indicator for pages and compact action buttons.
class AppProgressIndicator extends StatelessWidget {
  const AppProgressIndicator({super.key, this.value, this.color,
    this.backgroundColor, this.valueColor, this.strokeWidth = 3,
    this.semanticsLabel = 'Loading', this.semanticsValue});

  final double? value;
  final Color? color, backgroundColor;
  final Animation<Color?>? valueColor;
  final double strokeWidth;
  final String? semanticsLabel, semanticsValue;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: 32,
        child: CircularProgressIndicator(
          value: value ?? (reducedMotion ? 0.75 : null),
          color: color,
          backgroundColor: backgroundColor,
          valueColor: valueColor,
          strokeWidth: strokeWidth,
          strokeCap: StrokeCap.round,
          semanticsLabel: semanticsLabel,
          semanticsValue: semanticsValue,
        ),
      ),
    );
  }
}

class AppLoadingState extends StatelessWidget {
  const AppLoadingState({super.key, this.label = 'Loading…'});
  final String label;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const AppProgressIndicator(),
        const SizedBox(height: 16),
        Text(label, textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium),
      ]),
    ),
  );
}

/// Keeps visited tabs (including scroll/form state) mounted, but loads each only
/// on its first visit. Hidden tabs cannot receive focus or animate spinners.
class AppTabStack extends StatefulWidget {
  const AppTabStack({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<AppTabStack> createState() => _AppTabStackState();
}

class _AppTabStackState extends State<AppTabStack>
    with SingleTickerProviderStateMixin {
  final Set<int> _visited = {};
  late final AnimationController _controller = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 180), value: 1);
  late final Animation<double> _fade = _controller.drive(
    CurveTween(curve: Curves.easeOutCubic)).drive(Tween(begin: 0.7, end: 1.0));

  @override
  void didUpdateWidget(covariant AppTabStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    _visited.add(widget.index);
    return FadeTransition(opacity: _fade,
      child: IndexedStack(index: widget.index, sizing: StackFit.expand,
        children: List.generate(widget.children.length, (i) =>
          TickerMode(enabled: i == widget.index,
            child: ExcludeFocus(excluding: i != widget.index,
              child: _visited.contains(i) ? widget.children[i] : const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}
