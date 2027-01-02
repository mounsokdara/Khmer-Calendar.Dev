import 'package:flutter/material.dart';

/// Two soft circles drifting at different rates behind [child]. The gap between
/// the two rates is the parallax. Stays still when the system turns motion off.
class ParallaxBackground extends StatefulWidget {
  const ParallaxBackground({super.key, required this.farColor, required this.nearColor, required this.child});

  final Color farColor;
  final Color nearColor;
  final Widget child;

  @override
  State<ParallaxBackground> createState() => _ParallaxBackgroundState();
}

class _ParallaxBackgroundState extends State<ParallaxBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(vsync: this, duration: const Duration(milliseconds: 5400));

  static final Animatable<Offset> _farDrift = _loop(const Offset(-16, 20), const Offset(12, -12));
  static final Animatable<Offset> _nearDrift = _loop(const Offset(22, -18), const Offset(-18, 14));

  /// Rest, [a], [b] and back to rest, so the loop has no visible seam.
  static Animatable<Offset> _loop(Offset a, Offset b) => TweenSequence<Offset>([
        for (final (from, to) in [(Offset.zero, a), (a, b), (b, Offset.zero)])
          TweenSequenceItem(weight: 1, tween: Tween(begin: from, end: to).chain(CurveTween(curve: Curves.easeInOutSine))),
      ]);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _drift.reset();
    } else if (!_drift.isAnimating) {
      _drift.repeat();
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  Widget _circle(Animatable<Offset> path, double size, Color color) => IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _drift,
            builder: (context, child) => Transform.translate(offset: path.evaluate(_drift), child: child),
            child: Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(top: -80, right: -90, child: _circle(_farDrift, 280, widget.farColor)),
        Positioned(bottom: -100, left: -110, child: _circle(_nearDrift, 320, widget.nearColor)),
        widget.child,
      ],
    );
  }
}
