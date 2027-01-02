import 'package:flutter/material.dart';

/// Swaps pages side by side: the old one slides out while the new one slides in.
/// [direction] is 1 going forward and -1 going back.
class ParallelSlide extends StatelessWidget {
  const ParallelSlide({super.key, required this.pageKey, required this.direction, required this.duration, required this.child});

  final Object pageKey;
  final int direction;
  final Duration duration;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final current = ValueKey<Object>(pageKey);
    return ClipRect(
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: Curves.easeInOutCubicEmphasized,
        switchOutCurve: Curves.easeInOutCubicEmphasized.flipped,
        layoutBuilder: (shown, previous) => Stack(fit: StackFit.expand, children: [...previous, ?shown]),
        transitionBuilder: (child, animation) {
          final entering = child.key == current;
          final from = Offset((entering ? 1.0 : -1.0) * direction, 0);
          return IgnorePointer(
            ignoring: !entering,
            child: SlideTransition(position: Tween<Offset>(begin: from, end: Offset.zero).animate(animation), child: child),
          );
        },
        child: KeyedSubtree(key: current, child: child),
      ),
    );
  }
}
