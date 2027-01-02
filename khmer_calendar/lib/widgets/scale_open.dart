import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The iPhone like open and close: a page grows out of a small rect to fill the
/// screen and shrinks back into it. Used by startup, the end of setup and Weather.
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

/// The newest page opened for each group.
final _openPages = <Object, Route<void>>{};

/// Opens [page] out of the widget that owns [context], and closes back into it.
/// Every page runs its own animation, so several can move at the same time.
/// A new page in the same [group] closes the one before it.
Future<void> pushScaleOpen(BuildContext context, {required Widget page, Object? group}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final box = context.findRenderObject()! as RenderBox;
  final from = box.localToGlobal(Offset.zero, ancestor: navigator.context.findRenderObject()) & box.size;
  final previous = _openPages[group];
  if (previous != null && previous.isCurrent) navigator.pop();
  final route = _ScaleOpenRoute(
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
  );
  if (group != null) {
    _openPages[group] = route;
    route.completed.whenComplete(() {
      if (_openPages[group] == route) _openPages.remove(group);
    });
  }
  return navigator.push<void>(route);
}

class _ScaleOpenRoute extends PageRouteBuilder<void> {
  _ScaleOpenRoute({required super.pageBuilder, required super.transitionsBuilder, super.transitionDuration, super.reverseTransitionDuration});

  /// No barrier, so taps outside the moving window reach the page underneath.
  @override
  Widget buildModalBarrier() => const SizedBox.shrink();
}

/// Keeps [cover] up until [ready], then opens [child] out of the widget that
/// [cover] marks with the key it is given.
class ScaleOpenBoot extends StatefulWidget {
  const ScaleOpenBoot({super.key, required this.ready, required this.cover, required this.child});
  final bool ready;
  final Widget Function(Key iconKey) cover;
  final Widget child;

  @override
  State<ScaleOpenBoot> createState() => _ScaleOpenBootState();
}

class _ScaleOpenBootState extends State<ScaleOpenBoot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  final _icon = GlobalKey();
  Rect? _from;
  bool _started = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(ScaleOpenBoot old) {
    super.didUpdateWidget(old);
    _start();
  }

  void _start() {
    if (_started || !widget.ready) return;
    _started = true;
    // One frame later the cover is laid out, so the icon has a place.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = _icon.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || MediaQuery.disableAnimationsOf(context)) {
        setState(() => _done = true);
        return;
      }
      _from = box.localToGlobal(Offset.zero, ancestor: context.findRenderObject()) & box.size;
      _controller.forward().whenComplete(() {
        if (mounted) setState(() => _done = true);
      });
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final covering = _started && !_done;
    return Stack(
      fit: StackFit.expand,
      children: [
        covering ? widget.cover(_icon) : const SizedBox.shrink(),
        AnimatedBuilder(
          animation: _controller,
          child: widget.child,
          builder: (context, child) {
            final size = MediaQuery.sizeOf(context);
            final open = covering ? scaleOpenCurve.transform(_controller.value) : 1.0;
            final full = Offset.zero & size;
            final window = Rect.lerp(_from ?? full, full, open)!;
            return ClipRRect(
              clipper: _WindowClip(window, 32 * (1 - open)),
              clipBehavior: covering ? Clip.antiAlias : Clip.none,
              child: Opacity(
                opacity: covering ? (_controller.value * 4).clamp(0.0, 1.0) : 1,
                child: Transform(transform: windowMatrix(window, size), child: child),
              ),
            );
          },
        ),
      ],
    );
  }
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
