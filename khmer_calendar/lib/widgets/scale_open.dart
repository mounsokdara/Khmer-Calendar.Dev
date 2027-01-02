import 'dart:async';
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

/// Exposes the current parallel animation state (`isOpening` / `isClosing`)
/// to widgets inside a [ScaleOpenCard] page.
class ScaleOpenScope extends InheritedWidget {
  const ScaleOpenScope({
    super.key,
    required this.isOpening,
    required this.isClosing,
    required this.animation,
    required this.onOpen,
    required this.onClose,
    required super.child,
  });

  final bool isOpening;
  final bool isClosing;
  final Animation<double> animation;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  static ScaleOpenScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ScaleOpenScope>();

  @override
  bool updateShouldNotify(ScaleOpenScope old) =>
      isOpening != old.isOpening || isClosing != old.isClosing || animation != old.animation;
}

/// The newest page opened for each group.
final _openPages = <Object, _ScaleOpenRoute>{};

/// The [closed] item stretching from [from] to fill the screen, then giving way
/// to [child].
///
/// While [isOpening], everything inside [child] stays interactive like normal UI.
/// While [isClosing], inner interaction is disabled and tapping the shrinking
/// widget itself calls [onTapWhileClosing] so it acts as a button.
class _Morph extends StatelessWidget {
  const _Morph({
    required this.from,
    required this.open,
    required this.radius,
    required this.closed,
    required this.child,
    this.isOpening = true,
    this.isClosing = false,
    this.onTapWhileClosing,
  });

  final Rect from;
  final double open;
  final double radius;
  final Widget closed;
  final Widget child;
  final bool isOpening;
  final bool isClosing;
  final VoidCallback? onTapWhileClosing;

  @override
  Widget build(BuildContext context) {
    if (open >= 1 && !isClosing) return child;
    final size = MediaQuery.sizeOf(context);
    final closedShown = 1 - const Interval(0.1, 0.6).transform(open);
    final childShown = 1 - closedShown;
    final scaledChild = FittedBox(
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
      child: SizedBox.fromSize(size: size, child: child),
    );
    final childLayer = isClosing
        ? IgnorePointer(child: childShown >= 1 ? scaledChild : Opacity(opacity: childShown, child: scaledChild))
        : (childShown >= 1 ? scaledChild : Opacity(opacity: childShown, child: scaledChild));
    final content = ClipRRect(
      borderRadius: BorderRadius.circular(radius * (1 - open)),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (childShown > 0) childLayer,
          if (closedShown > 0)
            IgnorePointer(
              child: closedShown >= 1 ? closed : Opacity(opacity: closedShown, child: closed),
            ),
        ],
      ),
    );
    return Stack(
      children: [
        Positioned.fromRect(
          rect: Rect.lerp(from, Offset.zero & size, open)!,
          child: isClosing
              ? GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTapWhileClosing,
                  child: content,
                )
              : content,
        ),
      ],
    );
  }
}

/// A list item that grows into a full size [page] and shrinks back into its
/// place. Its spot in the list stays empty while the page is up. Every page runs
/// its own parallel animation: while opening, everything inside is interactive;
/// while closing, tapping the shrinking widget acts as a button to reopen it.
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
    final anim = _route?.parallelAnimation;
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
    if (active != null && active.isActive) {
      // Tapping the same card while it is closing smoothly reopens it in place.
      active.open();
      return;
    }
    final navigator = Navigator.of(context, rootNavigator: true);
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final from = box.localToGlobal(Offset.zero, ancestor: navigator.context.findRenderObject()) & box.size;
    final previous = _openPages[widget.group];
    if (previous != null && previous.isActive) previous.close();
    _detachRoute();

    final route = _ScaleOpenRoute(
      page: widget.page,
      card: widget.closed(() {}),
      from: from,
    );
    final group = widget.group;
    _openPages[group] = route;
    _route = route;
    navigator.push<void>(route);

    // Keep the list card visible until the pushed route has painted at least one frame
    // and begun moving away from its slot, so it never blinks out on tap.
    final anim = route.parallelAnimation;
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
  _ScaleOpenRoute({
    required Widget page,
    required Widget card,
    required this.from,
  })  : _page = RepaintBoundary(child: page),
        _card = RepaintBoundary(child: card),
        super(
          opaque: false,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (_, _, _) => const SizedBox.shrink(),
        );

  final Rect from;
  final Widget _page;
  final Widget _card;

  AnimationController? _anim;
  bool _removed = false;

  Animation<double>? get parallelAnimation => _anim;

  bool get isOpening {
    final s = _anim?.status;
    return s == AnimationStatus.forward || s == AnimationStatus.completed;
  }

  bool get isClosing => _anim?.status == AnimationStatus.reverse;

  @override
  void install() {
    super.install();
    final nav = navigator;
    if (nav == null) return;
    _anim = AnimationController(
      vsync: nav,
      duration: const Duration(milliseconds: 450),
      reverseDuration: const Duration(milliseconds: 380),
    )..addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_anim?.status == AnimationStatus.dismissed) _removeSelf();
      });
    }
  }

  void _removeSelf() {
    if (_removed) return;
    final nav = navigator;
    if (nav != null && isActive) {
      _removed = true;
      nav.removeRoute(this);
    }
  }

  void open() {
    final anim = _anim;
    if (anim == null || _removed) return;
    if (MediaQuery.maybeDisableAnimationsOf(navigator!.context) ?? false) {
      anim.value = 1;
      return;
    }
    anim.forward();
  }

  void close() {
    final anim = _anim;
    if (anim == null || _removed || isClosing) return;
    if (MediaQuery.maybeDisableAnimationsOf(navigator!.context) ?? false) {
      anim.value = 0;
      _removeSelf();
      return;
    }
    anim.reverse();
  }

  @override
  TickerFuture didPush() {
    final res = super.didPush();
    final anim = _anim;
    if (anim != null) {
      if (navigator != null && (MediaQuery.maybeDisableAnimationsOf(navigator!.context) ?? false)) {
        anim.value = 1;
      } else {
        anim.forward();
      }
    }
    return res;
  }

  @override
  void dispose() {
    _anim?.removeStatusListener(_onStatus);
    _anim?.dispose();
    _anim = null;
    super.dispose();
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final anim = _anim;
    if (anim == null) return _page;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) close();
      },
      child: AnimatedBuilder(
        animation: anim,
        child: _page,
        builder: (context, child) {
          final opening = isOpening;
          final closing = isClosing;
          final disable = MediaQuery.disableAnimationsOf(context);
          final scoped = ScaleOpenScope(
            isOpening: opening,
            isClosing: closing,
            animation: anim,
            onOpen: open,
            onClose: close,
            child: child!,
          );
          if (disable) return scoped;
          return _Morph(
            from: from,
            open: scaleOpenCurve.transform(anim.value),
            radius: 12,
            closed: _card,
            isOpening: opening,
            isClosing: closing,
            onTapWhileClosing: open,
            child: scoped,
          );
        },
      ),
    );
  }

  /// No barrier, so taps outside the moving window reach the list underneath.
  @override
  Widget buildModalBarrier() => const SizedBox.shrink();
}

/// Lets flows like Setup finish hand straight off to the shared [ScaleOpenBoot]
/// parallel open animation instead of hard-coding a separate splash transition.
class ScaleOpenBootScope extends InheritedWidget {
  const ScaleOpenBootScope({super.key, required this.play, required super.child});
  final void Function({Duration fadeIn, Duration hold}) play;

  static ScaleOpenBootScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ScaleOpenBootScope>();

  @override
  bool updateShouldNotify(ScaleOpenBootScope old) => play != old.play;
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

class _ScaleOpenBootState extends State<ScaleOpenBoot> with TickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  late final AnimationController _fadeInController = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  late final CurvedAnimation _fadeInAnim = CurvedAnimation(parent: _fadeInController, curve: Curves.easeOutCubic);
  final _icon = GlobalKey();
  Timer? _holdTimer;
  Rect? _from;
  bool _started = false;
  bool _done = false;
  bool _fadingIn = false;
  int _playGen = 0;

  bool get isOpening => _controller.status == AnimationStatus.forward || _controller.status == AnimationStatus.completed;
  bool get isClosing => _controller.status == AnimationStatus.reverse;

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
    _beginOpen(_playGen);
  }

  /// Cross-fades [cover] in over [fadeIn], holds for [hold], then runs the
  /// shared parallel icon-to-app [_Morph] animation.
  void _play({Duration fadeIn = Duration.zero, Duration hold = Duration.zero}) {
    if (!mounted) return;
    final gen = ++_playGen;
    _holdTimer?.cancel();
    _controller.stop();
    _controller.value = 0;
    _fadeInController.stop();
    _fadeInController.value = 0;
    if (fadeIn > Duration.zero && !MediaQuery.disableAnimationsOf(context)) {
      _fadeInController.duration = fadeIn;
      setState(() {
        _started = true;
        _done = false;
        _fadingIn = true;
        _from = null;
      });
      _fadeInController.forward().whenComplete(() {
        if (!mounted || gen != _playGen) return;
        setState(() => _fadingIn = false);
        _scheduleOpen(gen, hold);
      });
    } else {
      setState(() {
        _started = true;
        _done = false;
        _fadingIn = false;
        _from = null;
      });
      _scheduleOpen(gen, hold);
    }
  }

  void _scheduleOpen(int gen, Duration hold) {
    if (hold > Duration.zero) {
      _holdTimer = Timer(hold, () {
        if (mounted && gen == _playGen) _beginOpen(gen);
      });
    } else {
      _beginOpen(gen);
    }
  }

  void _beginOpen(int gen) {
    // One frame later the cover is laid out, so the icon has a place.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || gen != _playGen) return;
      final box = _icon.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || MediaQuery.disableAnimationsOf(context)) {
        setState(() => _done = true);
        return;
      }
      setState(() => _from = box.localToGlobal(Offset.zero, ancestor: context.findRenderObject()) & box.size);
      _controller.forward().whenComplete(() {
        if (mounted && gen == _playGen) setState(() => _done = true);
      });
    });
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _fadeInAnim.dispose();
    _fadeInController.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final covering = _started && !_done;
    final cover = covering ? widget.cover(_icon, _from != null) : const SizedBox.shrink();
    return ScaleOpenBootScope(
      play: _play,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!_fadingIn) cover,
          AnimatedBuilder(
            animation: _controller,
            child: RepaintBoundary(child: widget.child),
            builder: (context, child) => _Morph(
              // Empty until the icon has a place, so nothing flashes over the cover.
              // Keep unclipped while the cover is still fading in on top.
              from: covering && !_fadingIn ? _from ?? Rect.zero : Offset.zero & MediaQuery.sizeOf(context),
              open: covering && !_fadingIn ? scaleOpenCurve.transform(_controller.value) : 1,
              radius: 32,
              closed: widget.icon,
              isOpening: covering ? isOpening : true,
              isClosing: covering ? isClosing : false,
              child: child!,
            ),
          ),
          if (_fadingIn)
            FadeTransition(
              opacity: _fadeInAnim,
              child: cover,
            ),
        ],
      ),
    );
  }
}
