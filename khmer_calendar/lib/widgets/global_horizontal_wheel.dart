import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Mouse wheel and Alt + wheel for every horizontal scrollable in the app.
///
/// It is attached once, in `_AppScrollBehavior.buildScrollbar` (main.dart), so every horizontal
/// ListView, SingleChildScrollView and the like gets it with no import and no extra widget.
///
/// - Wheel over a horizontal scrollable moves it sideways. When it cannot move any further in that
///   direction the wheel is left alone, so the page behind it keeps scrolling.
/// - Alt + wheel always drives the horizontal scrollable under the pointer, and the page behind it
///   does not move (even when the scrollable is already at its end).
/// - Ctrl / Cmd (zoom) and Shift (Flutter's own axis swap) are left to their existing handlers,
///   and a PageView is left to its owner, which pages one step per wheel notch.
class GlobalHorizontalWheel extends StatelessWidget {
  const GlobalHorizontalWheel({super.key, required this.child});

  final Widget child;

  void _onSignal(BuildContext context, PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed || keyboard.isMetaPressed || keyboard.isShiftPressed) return;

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
    final alt = keyboard.isAltPressed;
    // Flutter already handles a wheel that moves along x, unless Alt asks for the override.
    if (!alt && dx.abs() > dy.abs()) return;
    final dominant = dy.abs() >= dx.abs() ? dy : dx;
    if (dominant == 0) return;

    final delta = axisDirectionIsReversed(scrollable.axisDirection) ? -dominant : dominant;
    final target = (position.pixels + delta).clamp(position.minScrollExtent, position.maxScrollExtent).toDouble();
    final canMove = (target - position.pixels).abs() >= 0.5;
    if (!canMove && !alt) return;

    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (!canMove || !position.hasPixels) return;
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
