import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The iPhone like open and close: a page grows out of a small rect to fill the
/// screen and shrinks back into it. Used by the end of setup and by Weather.
const Curve scaleOpenCurve = Cubic(0.4, 0, 0.2, 1);

/// Scales a full screen page so it covers [window].
Matrix4 windowMatrix(Rect window, Size size) {
  if (size.isEmpty) return Matrix4.identity();
  final scale = math.max(window.width / size.width, window.height / size.height);
  final shift = window.center - size.center(Offset.zero) * scale;
  return Matrix4.diagonal3Values(scale, scale, 1)..setTranslationRaw(shift.dx, shift.dy, 0);
}

/// Where [OpenWindow] currently draws the app. Null means full screen.
final openWindow = ValueNotifier<Rect?>(null);

class OpenWindow extends StatelessWidget {
  const OpenWindow({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Rect?>(
        valueListenable: openWindow,
        // Keeps the app as its own layer, so scaling it does not repaint it every frame.
        child: RepaintBoundary(child: child),
        builder: (context, window, child) => Transform(
          transform: window == null ? Matrix4.identity() : windowMatrix(window, MediaQuery.sizeOf(context)),
          child: child,
        ),
      );
}

/// Opens [page] out of the widget that owns [context], and closes back into it.
Future<void> pushScaleOpen(BuildContext context, {required Widget page}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final box = context.findRenderObject()! as RenderBox;
  final from = box.localToGlobal(Offset.zero, ancestor: navigator.context.findRenderObject()) & box.size;
  return navigator.push<void>(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 450),
      reverseTransitionDuration: const Duration(milliseconds: 380),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (context, animation, _, child) {
        if (MediaQuery.disableAnimationsOf(context)) return child;
        return AnimatedBuilder(
          animation: animation,
          child: RepaintBoundary(child: child),
          builder: (context, child) {
            final size = MediaQuery.sizeOf(context);
            final open = scaleOpenCurve.transform(animation.value);
            final window = Rect.lerp(from, Offset.zero & size, open)!;
            return ClipRRect(
              clipper: _WindowClip(window, 16 * (1 - open)),
              child: Opacity(
                opacity: (animation.value * 4).clamp(0.0, 1.0),
                child: Transform(transform: windowMatrix(window, size), child: child),
              ),
            );
          },
        );
      },
    ),
  );
}

class _WindowClip extends CustomClipper<RRect> {
  const _WindowClip(this.window, this.radius);
  final Rect window;
  final double radius;

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(window, Radius.circular(radius));

  @override
  bool shouldReclip(_WindowClip old) => old.window != window || old.radius != radius;
}
