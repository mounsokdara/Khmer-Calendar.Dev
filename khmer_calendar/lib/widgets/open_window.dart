import 'dart:math' as math;

import 'package:flutter/material.dart';

final openWindow = ValueNotifier<Rect?>(null);

class OpenWindow extends StatelessWidget {
  const OpenWindow({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Rect?>(
        valueListenable: openWindow,
        // Keeps the app as its own layer, so scaling it does not repaint it every frame.
        child: RepaintBoundary(child: child),
        builder: (context, window, child) {
          final size = MediaQuery.sizeOf(context);
          var matrix = Matrix4.identity();
          if (window != null && !size.isEmpty) {
            final scale = math.max(window.width / size.width, window.height / size.height);
            final shift = window.center - size.center(Offset.zero) * scale;
            matrix = Matrix4.diagonal3Values(scale, scale, 1)..setTranslationRaw(shift.dx, shift.dy, 0);
          }
          return Transform(transform: matrix, child: child);
        },
      );
}
