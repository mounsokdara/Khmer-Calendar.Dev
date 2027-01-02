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

/// The [closed] item stretching from [from] to fill the screen, then giving way
/// to [child].
class _Morph extends StatelessWidget {
  const _Morph({required this.from, required this.open, required this.radius, required this.closed, required this.child});
  final Rect from;
  final double open;
  final double radius;
  final Widget closed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (open >= 1) return child;
    final size = MediaQuery.sizeOf(context);
    final closedShown = 1 - const Interval(0.1, 0.6).transform(open);
    final childShown = 1 - closedShown;
    final scaledChild = FittedBox(fit: BoxFit.cover, alignment: Alignment.topCenter, child: SizedBox.fromSize(size: size, child: child));
    return Stack(
      children: [
        Positioned.fromRect(
          rect: Rect.lerp(from, Offset.zero & size, open)!,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius * (1 - open)),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (childShown > 0)
                  childShown >= 1 ? scaledChild : Opacity(opacity: childShown, child: scaledChild),
                if (closedShown > 0)
                  IgnorePointer(
                    child: closedShown >= 1 ? closed : Opacity(opacity: closedShown, child: closed),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A list item that grows into a full size [page] and shrinks back into its
/// place. Its spot in the list stays empty while the page is up. Every page runs
/// its own animation, and a new one in the same [group] closes the one before.
class ScaleOpenCard extends StatefulWidget {
  const ScaleOpenCard({super.key, required this.group, required this.page, required this.closed});
  final Object group;
  final Widget page;
  final Widget Function(VoidCallback open) closed;

  @override
  State<ScaleOpenCard> createState() => _ScaleOpenCardState();
}

class _ScaleOpenCardState extends State<ScaleOpenCard> {
  bool _away = false;
  _ScaleOpenRoute? _route;
  VoidCallback? _animListener;
  AnimationStatusListener? _statusListener;

  void _detachRoute() {
    final anim = _route?.animation;
    if (anim != null) {
      if (_animListener != null) anim.removeListener(_animListener!);
      if (_statusListener != null) anim.removeStatusListener(_statusListener!);
    }
    _animListener = null;
    _statusListener = null;
    _route = null;
  }

  void _showCard(_ScaleOpenRoute route) {
    if (_route == route) _detachRoute();
    if (mounted && _away) setState(() => _away = false);
  }

  void _open() {
    final active = _route;
    if (active != null && active.isCurrent) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final from = box.localToGlobal(Offset.zero, ancestor: navigator.context.findRenderObject()) & box.size;
    final previous = _openPages[widget.group];
    if (previous != null && previous.isCurrent) navigator.pop();
    _detachRoute();
    final route = _ScaleOpenRoute(page: widget.page, card: widget.closed(() {}), from: from);
    final group = widget.group;
    _openPages[group] = route;
    _route = route;
    navigator.push<void>(route);

    // Keep the list card visible until the pushed route has painted at least one frame
    // and begun moving away from its slot, so it never blinks out on tap.
    final anim = route.animation;
    if (anim != null) {
      var painted = false;
      void syncVisibility() {
        if (!mounted || _route != route) return;
        if (!painted) return;
        final shouldHide = route.isActive && (anim.value > 0 || anim.isCompleted);
        if (shouldHide && !_away) setState(() => _away = true);
      }

      _animListener = syncVisibility;
      _statusListener = (status) {
        if (status == AnimationStatus.dismissed) _showCard(route);
      };
      anim.addListener(_animListener!);
      anim.addStatusListener(_statusListener!);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        painted = true;
        syncVisibility();
      });
    }

    route.completed.whenComplete(() {
      if (_openPages[group] == route) _openPages.remove(group);
      _showCard(route);
    });
  }

  @override
  void dispose() {
    _detachRoute();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Visibility(
        visible: !_away,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: widget.closed(_open),
      );
}

class _ScaleOpenRoute extends PageRouteBuilder<void> {
  _ScaleOpenRoute({required Widget page, required Widget card, required this.from})
      : _card = RepaintBoundary(child: card),
        super(
          opaque: false,
          transitionDuration: const Duration(milliseconds: 450),
          reverseTransitionDuration: const Duration(milliseconds: 380),
          pageBuilder: (_, _, _) => page,
        );

  final Rect from;
  final Widget _card;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedBuilder(
      animation: animation,
      child: RepaintBoundary(child: child),
      builder: (context, child) => _Morph(from: from, open: scaleOpenCurve.transform(animation.value), radius: 12, closed: _card, child: child!),
    );
  }

  /// No barrier, so taps outside the moving window reach the list underneath.
  @override
  Widget buildModalBarrier() => const SizedBox.shrink();
}

/// Keeps [cover] up until [ready], then grows [icon] from the spot [cover] marks
/// with the key into [child]. The cover hides its own icon while [away].
class ScaleOpenBoot extends StatefulWidget {
  const ScaleOpenBoot({super.key, required this.ready, required this.cover, required this.icon, required this.child});
  final bool ready;
  final Widget Function(Key iconKey, bool away) cover;
  final Widget icon;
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
      setState(() => _from = box.localToGlobal(Offset.zero, ancestor: context.findRenderObject()) & box.size);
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
        covering ? widget.cover(_icon, _from != null) : const SizedBox.shrink(),
        AnimatedBuilder(
          animation: _controller,
          child: RepaintBoundary(child: widget.child),
          builder: (context, child) => _Morph(
            // Empty until the icon has a place, so nothing flashes over the cover.
            from: covering ? _from ?? Rect.zero : Offset.zero & MediaQuery.sizeOf(context),
            open: covering ? scaleOpenCurve.transform(_controller.value) : 1,
            radius: 32,
            closed: widget.icon,
            child: child!,
          ),
        ),
      ],
    );
  }
}
