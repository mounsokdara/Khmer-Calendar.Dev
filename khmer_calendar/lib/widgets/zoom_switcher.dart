import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

typedef ZoomPeek = String? Function(int steps);

typedef MorphBuilder = Widget Function(BuildContext context, Size size, int lower, double t);

/// Exposes the current parallel animation state (`isOpening` / `isClosing`)
/// for widgets inside a [ZoomSwitcher] transition.
class ZoomScope extends InheritedWidget {
  const ZoomScope({
    super.key,
    required this.isOpening,
    required this.isClosing,
    required this.isPinching,
    this.onReopen,
    required super.child,
  });

  final bool isOpening;
  final bool isClosing;
  final bool isPinching;
  final VoidCallback? onReopen;

  static ZoomScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ZoomScope>();

  @override
  bool updateShouldNotify(ZoomScope old) =>
      isOpening != old.isOpening || isClosing != old.isClosing || isPinching != old.isPinching;
}

class ZoomController {
  _ZoomSwitcherState? _s;

  final ValueNotifier<int?> liveStep = ValueNotifier<int?>(null);

  void start(Offset focal) => _s?._start(focal);

  void update(double scale) => _s?._update(scale);

  void end() => _s?._end();
}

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

  final String viewKey;

  final int index;

  final Widget child;

  final MorphBuilder morph;
  final ZoomController? controller;
  final ZoomPeek? peek;

  final int levelsIn;
  final int levelsOut;

  final ValueChanged<String>? onCommit;

  final VoidCallback? onLimit;

  @override
  State<ZoomSwitcher> createState() => _ZoomSwitcherState();
}

class _ZoomSwitcherState extends State<ZoomSwitcher> with TickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 380);

  static const _fullPinch = 1.6;

  static const _commitAt = 0.3;

  static const _stretch = 0.2;
  static const _stiffness = 0.4;

  static const _snapEps = 0.004;

  static const _slop = 0.12;

  late final AnimationController _c = AnimationController(vsync: this, duration: _duration, value: 1)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && _from != null && mounted) {
        setState(() => _from = null);
      }
    });

  late final AnimationController _z = AnimationController.unbounded(vsync: this, value: 0);
  late final Listenable _both = Listenable.merge([_c, _z]);

  int? _from;

  bool _live = false;
  bool _settling = false;
  bool _suppress = false;
  bool _atLimit = false;
  bool _armed = false;
  double _offset = 0;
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

  double _elastic(double over) => _stretch * (1 - 1 / (over * _stiffness / _stretch + 1));

  double _resist(double raw) {
    if (raw > _hi) return _hi + _elastic(raw - _hi);
    if (raw < _lo) return _lo - _elastic(_lo - raw);
    return raw;
  }

  void _start(Offset focal) {
    if (_settling && _suppress) return;
    _offset = 0;
    _armed = !(_live && _settling);
    if (!_armed) _engage();
  }

  void _engage() {
    _armed = false;
    _c.stop();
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
    if (scale <= 0) return;
    final moved = math.log(scale) / math.log(_fullPinch);
    if (_armed) {
      if (moved.abs() < _slop) return;
      _offset = moved.sign * _slop;
      _engage();
    }
    if (!_live || _settling) return;
    final raw = _origin + moved - _offset;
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
    _armed = false;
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
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _live && gen == _gen) setState(_resetLive);
        });
      } else {
        setState(_resetLive);
      }
    });
  }

  void _reopenFromClosing() {
    final from = _from;
    if (from == null || widget.index >= from) return;
    final backKey = widget.peek?.call(from - widget.index);
    if (backKey == null) return;
    final gen = ++_gen;
    _suppress = true;
    _c.reverse().whenComplete(() {
      if (!mounted || gen != _gen) return;
      widget.onCommit?.call(backKey);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && gen == _gen) setState(_resetLive);
      });
    });
  }

  Widget _frame(
    BuildContext context,
    Size size,
    double pos, {
    required bool isOpening,
    required bool isClosing,
    required bool isPinching,
    VoidCallback? onReopen,
  }) {
    final lo = (widget.index - widget.levelsOut).toDouble();
    final hi = (widget.index + widget.levelsIn).toDouble();
    if (hi <= lo) return widget.child;
    final p = pos.clamp(lo, hi).toDouble();
    var lower = p.floor();
    if (lower >= hi) lower = hi.toInt() - 1;
    var t = p - lower;
    if (t < _snapEps) t = 0;
    if (t > 1 - _snapEps) t = 1;
    return ZoomScope(
      isOpening: isOpening,
      isClosing: isClosing,
      isPinching: isPinching,
      onReopen: onReopen,
      child: widget.morph(context, size, lower, t),
    );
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
                final isOpening = z >= 0;
                final isClosing = z < 0;
                final f = _frame(
                  context,
                  size,
                  widget.index + z.clamp(_lo, _hi).toDouble(),
                  isOpening: isOpening,
                  isClosing: isClosing,
                  isPinching: !_settling,
                );
                return over > 0 ? Transform.scale(scale: 1 + over * 0.25, child: f) : f;
              }
              final from = _from;
              if (from != null && _c.value < 1) {
                final e = Curves.easeInOutCubic.transform(_c.value);
                final isOpening = widget.index >= from;
                final isClosing = widget.index < from;
                return _frame(
                  context,
                  size,
                  from + (widget.index - from) * e,
                  isOpening: isOpening,
                  isClosing: isClosing,
                  isPinching: false,
                  onReopen: isClosing ? _reopenFromClosing : null,
                );
              }
              return widget.child;
            },
          );
        },
      ),
    );
  }
}
