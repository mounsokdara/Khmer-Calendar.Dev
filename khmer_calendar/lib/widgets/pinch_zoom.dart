import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class PinchZoom extends StatefulWidget {
  const PinchZoom({
    super.key,
    required this.onStart,
    required this.onUpdate,
    required this.onEnd,
    required this.child,
    this.onWheelStart,
  });

  final ValueChanged<Offset> onStart;
  final ValueChanged<Offset>? onWheelStart;
  final ValueChanged<double> onUpdate;
  final VoidCallback onEnd;
  final Widget child;

  @override
  State<PinchZoom> createState() => _PinchZoomState();
}

bool get _zoomKeyHeld {
  final keys = HardwareKeyboard.instance.logicalKeysPressed;
  return keys.contains(LogicalKeyboardKey.controlLeft) ||
      keys.contains(LogicalKeyboardKey.controlRight) ||
      keys.contains(LogicalKeyboardKey.metaLeft) ||
      keys.contains(LogicalKeyboardKey.metaRight);
}

class _ZoomKeyPhysics extends ScrollPhysics {
  const _ZoomKeyPhysics({super.parent});

  @override
  _ZoomKeyPhysics applyTo(ScrollPhysics? ancestor) => _ZoomKeyPhysics(parent: buildParent(ancestor));

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) => !_zoomKeyHeld && super.shouldAcceptUserOffset(position);
}

class _PinchZoomState extends State<PinchZoom> {
  static const _wheelUnits = 200.0;

  static const _wheelIdle = Duration(milliseconds: 160);

  final _points = <int, Offset>{};
  double _base = 0;
  bool _active = false;

  bool _wheelActive = false;
  double _wheelScale = 1;
  Timer? _wheelTimer;

  double get _span {
    final v = _points.values.toList();
    return (v[0] - v[1]).distance;
  }

  Offset get _center {
    final v = _points.values.toList();
    return (v[0] + v[1]) / 2;
  }

  @override
  void dispose() {
    _wheelTimer?.cancel();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    if (e.kind == PointerDeviceKind.mouse) return;
    _points[e.pointer] = e.position;
    if (_points.length == 2 && !_active) {
      _base = _span;
      if (_base <= 0) return;
      _active = true;
      widget.onStart(_center);
    }
  }

  void _move(PointerMoveEvent e) {
    if (!_points.containsKey(e.pointer)) return;
    _points[e.pointer] = e.position;
    if (_active && _points.length >= 2 && _base > 0) widget.onUpdate(_span / _base);
  }

  void _up(PointerEvent e) {
    _points.remove(e.pointer);
    if (_active && _points.length < 2) {
      _active = false;
      _base = 0;
      widget.onEnd();
    }
  }

  void _padStart(PointerPanZoomStartEvent e) => widget.onStart(e.position);

  void _padUpdate(PointerPanZoomUpdateEvent e) => widget.onUpdate(e.scale);

  void _padEnd(PointerPanZoomEndEvent e) => widget.onEnd();

  void _signal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      if (!_zoomKeyHeld) return;
      final dy = e.scrollDelta.dy;
      if (dy == 0) return;
      GestureBinding.instance.pointerSignalResolver.register(e, (_) => _wheel(e.position, math.exp(-dy / _wheelUnits)));
    } else if (e is PointerScaleEvent) {
      if (e.scale <= 0) return;
      GestureBinding.instance.pointerSignalResolver.register(e, (_) => _wheel(e.position, e.scale));
    }
  }

  void _wheel(Offset at, double factor) {
    if (_active) return;
    if (!_wheelActive) {
      _wheelActive = true;
      _wheelScale = 1;
      (widget.onWheelStart ?? widget.onStart)(at);
    }
    _wheelScale *= factor;
    widget.onUpdate(_wheelScale);
    _wheelTimer?.cancel();
    _wheelTimer = Timer(_wheelIdle, _wheelDone);
  }

  void _wheelDone() {
    if (!_wheelActive) return;
    _wheelActive = false;
    _wheelScale = 1;
    widget.onEnd();
  }

  @override
  Widget build(BuildContext context) {
    final base = ScrollConfiguration.of(context);
    return ScrollConfiguration(
      behavior: base.copyWith(physics: _ZoomKeyPhysics(parent: base.getScrollPhysics(context))),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        onPointerPanZoomStart: _padStart,
        onPointerPanZoomUpdate: _padUpdate,
        onPointerPanZoomEnd: _padEnd,
        onPointerSignal: _signal,
        child: widget.child,
      ),
    );
  }
}
