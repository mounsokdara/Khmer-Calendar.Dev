import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

/// The key of the view [steps] levels away from the current one (positive = more zoomed in,
/// negative = more zoomed out), or null when there is none.
typedef ZoomPeek = String? Function(int steps);

/// Builds the frame between two neighbouring views. [lower] is the index of the more zoomed-out
/// one; [t] runs from 0 (that view at rest) to 1 (the next, more zoomed-in view at rest). The
/// frame has to be made of what is already on screen: the grid resizes into the next grid, the
/// parts that are new grow in and the parts that go away slide off. No stacked fade.
typedef MorphBuilder = Widget Function(BuildContext context, Size size, int lower, double t);

/// Lets a pinch detector drive a [ZoomSwitcher] live.
class ZoomController {
  _ZoomSwitcherState? _s;

  /// While a pinch (or its settle animation) is running: the level the view is currently
  /// nearest to, as an offset in levels from the view the pinch started on (+ in, - out).
  /// `null` when no pinch is active. Lets UI such as the view menu follow the pinch live.
  final ValueNotifier<int?> liveStep = ValueNotifier<int?>(null);

  /// A pinch (or a Ctrl + wheel burst) began at [focal] (global position).
  void start(Offset focal) => _s?._start(focal);

  /// Cumulative pinch scale since [start]: 1 = unchanged, >1 spread, <1 pinched.
  void update(double scale) => _s?._update(scale);

  /// The fingers lifted.
  void end() => _s?._end();
}

/// Switches between calendar views by morphing one into the next.
///
/// Nothing is cross-faded: [morph] draws every in-between frame from the grid that is already
/// on screen. The same frames are used for
/// * a **pinch / Ctrl + wheel**, which drives the position live, travelling through every level
///   in one gesture. Releasing snaps to the nearest level ([onCommit]); releasing before 30% of
///   a level springs back. Past the first or last level the view stretches against heavy
///   resistance ([onLimit] fires once when the stop is reached);
/// * a **menu / tap** switch, where [viewKey] changes with no pinch and the morph plays as a
///   short eased transition, through the levels in between when the views are not neighbours.
class ZoomSwitcher extends StatefulWidget {
  const ZoomSwitcher({
    super.key,
    required this.viewKey,
    required this.index,
    required this.child,
    required this.morph,
    this.controller,
    this.peek,
    this.levelsIn = 0,
    this.levelsOut = 0,
    this.onCommit,
    this.onLimit,
  });

  /// Identifies the current view. A change (without a live pinch) starts a timed transition.
  final String viewKey;

  /// Index of the current view among all the levels, most zoomed-out first.
  final int index;

  /// The current view at rest.
  final Widget child;

  final MorphBuilder morph;
  final ZoomController? controller;
  final ZoomPeek? peek;

  /// How many levels exist beyond the current view when zooming in / out.
  final int levelsIn;
  final int levelsOut;

  /// Called with the target view's key when a pinch is released far enough to switch to it.
  final ValueChanged<String>? onCommit;

  /// Called once each time a pinch pushes past the first or last level.
  final VoidCallback? onLimit;

  @override
  State<ZoomSwitcher> createState() => _ZoomSwitcherState();
}

class _ZoomSwitcherState extends State<ZoomSwitcher> with TickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 380);

  /// Pinch ratio that equals one level.
  static const _fullPinch = 1.6;

  /// Fraction of a level a release must be past to move on rather than spring back.
  static const _commitAt = 0.3;

  /// The most the view can stretch past the last level (in levels) and how stiff it is at the
  /// start: the lower the stiffness, the heavier the pull feels.
  static const _stretch = 0.2;
  static const _stiffness = 0.4;

  /// Below this distance (in levels) from a whole level only that level is drawn.
  static const _snapEps = 0.004;

  late final AnimationController _c = AnimationController(vsync: this, duration: _duration, value: 1)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && _from != null && mounted) {
        setState(() => _from = null);
      }
    });

  /// Live pinch position in levels from the view the pinch started on (+ in, - out). It already
  /// includes the rubber-band resistance, and is driven by the spring when the fingers lift.
  late final AnimationController _z = AnimationController.unbounded(vsync: this, value: 0);
  late final Listenable _both = Listenable.merge([_c, _z]);

  // Timed transition: the index of the view it started from (null = none running).
  int? _from;

  // Live pinch.
  bool _live = false;
  bool _settling = false;
  bool _suppress = false;
  bool _atLimit = false;
  double _origin = 0;
  int _gen = 0;

  double get _lo => -widget.levelsOut.toDouble();
  double get _hi => widget.levelsIn.toDouble();

  @override
  void initState() {
    super.initState();
    widget.controller?._s = this;
    _z.addListener(_publishStep);
  }

  @override
  void didUpdateWidget(covariant ZoomSwitcher old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      if (old.controller?._s == this) old.controller?._s = null;
      widget.controller?._s = this;
    }
    if (old.viewKey == widget.viewKey) return;
    if (_suppress || _live) {
      // The switch was already shown live; just drop the helper layers.
      _suppress = false;
      _resetLive();
      return;
    }
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _from = null;
      _c.value = 1;
      return;
    }
    _from = old.index;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _z.removeListener(_publishStep);
    if (widget.controller?._s == this) widget.controller?._s = null;
    _c.dispose();
    _z.dispose();
    super.dispose();
  }

  /// Tells the controller which level is nearest. Deferred when called while the framework is
  /// building (e.g. from [didUpdateWidget]), since listeners may call setState.
  void _publishStep() {
    final c = widget.controller;
    if (c == null) return;
    final int? step = _live ? _z.value.round().clamp(-widget.levelsOut, widget.levelsIn).toInt() : null;
    if (c.liveStep.value == step) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.controller == c) c.liveStep.value = step;
      });
    } else {
      c.liveStep.value = step;
    }
  }

  void _resetLive() {
    _gen++;
    _z.stop();
    _live = false;
    _settling = false;
    _atLimit = false;
    _origin = 0;
    _from = null;
    _z.value = 0;
    _c.value = 1;
    _publishStep();
  }

  /// Rubber band: past either end the view only follows the fingers a little, and ever less.
  double _elastic(double over) => _stretch * (1 - 1 / (over * _stiffness / _stretch + 1));

  double _resist(double raw) {
    if (raw > _hi) return _hi + _elastic(raw - _hi);
    if (raw < _lo) return _lo - _elastic(_lo - raw);
    return raw;
  }

  void _start(Offset focal) {
    if (_settling && _suppress) return;
    _c.stop();
    // A spring-back that is still running is picked up where it is, not restarted from zero.
    final carry = _live && _settling ? _z.value : 0.0;
    _gen++;
    _z.stop();
    setState(() {
      _from = null;
      _live = true;
      _settling = false;
      _atLimit = false;
      _origin = carry.clamp(_lo, _hi).toDouble();
      _z.value = _origin;
    });
    _publishStep();
  }

  void _update(double scale) {
    if (!_live || _settling || scale <= 0) return;
    final raw = _origin + math.log(scale) / math.log(_fullPinch);
    final over = raw > _hi || raw < _lo;
    if (over && !_atLimit) {
      _atLimit = true;
      widget.onLimit?.call();
    } else if (!over) {
      _atLimit = false;
    }
    _z.value = _resist(raw);
  }

  void _end() {
    if (!_live || _settling) return;
    final z = _z.value;
    final a = z.abs();
    final whole = a.floor();
    final steps = whole + (a - whole >= _commitAt ? 1 : 0);
    final target = ((z < 0 ? -steps : steps).toDouble().clamp(_lo, _hi)).round();
    if (target == 0 && a < 0.001) {
      setState(_resetLive);
      return;
    }
    _settling = true;
    final gen = ++_gen;
    final committing = target != 0;
    String? key;
    if (committing) {
      key = widget.peek?.call(target);
      if (key == null) {
        setState(_resetLive);
        return;
      }
      _suppress = true;
    }
    // Moving on is quick; coming back from the rubber band is slower and critically damped,
    // so it eases in without bouncing.
    final stretched = z > _hi || z < _lo;
    final spring = SpringDescription.withDampingRatio(
      mass: 1,
      stiffness: stretched ? 150 : 260,
      ratio: 1,
    );
    _z.animateWith(SpringSimulation(spring, z, target.toDouble(), 0)).whenComplete(() {
      if (!mounted || gen != _gen) return;
      if (committing) {
        widget.onCommit?.call(key!);
        // If the parent did not switch views, do not stay stuck on the other view.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _live && gen == _gen) setState(_resetLive);
        });
      } else {
        setState(_resetLive);
      }
    });
  }

  /// The frame at [pos], a position in view indexes (2.5 = half way from view 2 to view 3).
  Widget _frame(BuildContext context, Size size, double pos) {
    final lo = (widget.index - widget.levelsOut).toDouble();
    final hi = (widget.index + widget.levelsIn).toDouble();
    if (hi <= lo) return widget.child;
    final p = pos.clamp(lo, hi).toDouble();
    var lower = p.floor();
    if (lower >= hi) lower = hi.toInt() - 1;
    var t = p - lower;
    if (t < _snapEps) t = 0;
    if (t > 1 - _snapEps) t = 1;
    return widget.morph(context, size, lower, t);
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          return AnimatedBuilder(
            animation: _both,
            builder: (context, _) {
              if (_live) {
                final z = _z.value;
                final over = z > _hi ? z - _hi : (z < _lo ? _lo - z : 0.0);
                final f = _frame(context, size, widget.index + z.clamp(_lo, _hi).toDouble());
                return over > 0 ? Transform.scale(scale: 1 + over * 0.25, child: f) : f;
              }
              final from = _from;
              if (from != null && _c.value < 1) {
                final e = Curves.easeInOutCubic.transform(_c.value);
                return _frame(context, size, from + (widget.index - from) * e);
              }
              return widget.child;
            },
          );
        },
      ),
    );
  }
}
