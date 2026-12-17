import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class GlobalHorizontalWheel extends StatelessWidget {
  const GlobalHorizontalWheel({super.key, required this.child});

  final Widget child;

  void _onSignal(BuildContext context, PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed || keyboard.isMetaPressed || keyboard.isShiftPressed || keyboard.isAltPressed) return;

    final scrollable = context.findAncestorStateOfType<ScrollableState>();
    if (scrollable == null) return;
    if (axisDirectionToAxis(scrollable.axisDirection) != Axis.horizontal) return;
    if (scrollable.widget.controller is PageController) return;

    final ScrollPosition position;
    try {
      position = scrollable.position;
    } catch (_) {
      return;
    }
    if (!position.hasPixels || !position.hasContentDimensions) return;

    final dx = event.scrollDelta.dx;
    final dy = event.scrollDelta.dy;
    if (dx.abs() > dy.abs() || dy == 0) return;

    final delta = axisDirectionIsReversed(scrollable.axisDirection) ? -dy : dy;
    final target = (position.pixels + delta).clamp(position.minScrollExtent, position.maxScrollExtent).toDouble();
    if ((target - position.pixels).abs() < 0.5) return;

    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (!position.hasPixels) return;
      final p = position;
      if (p is ScrollPositionWithSingleContext) {
        p.pointerScroll(delta);
      } else {
        p.jumpTo(target);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: (event) => _onSignal(context, event),
      child: child,
    );
  }
}
