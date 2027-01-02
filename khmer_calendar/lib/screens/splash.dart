import 'package:flutter/material.dart';

import '../i18n.dart';
import '../store.dart';
import '../theme.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key, required this.store, this.iconKey, this.hideIcon = false});
  final AppStore store;

  /// Marks the icon, so the app can open out of it.
  final Key? iconKey;

  /// True while the icon is away, growing into the app.
  final bool hideIcon;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with SingleTickerProviderStateMixin {
  late final AnimationController _drift;
  /// Three keyframes (not a single lerp) so the far layer drifts out, eases
  /// through a second resting point, then eases back: a slow, ambient loop
  /// instead of a back-and-forth bounce.
  static final Animatable<Offset> _farDrift = TweenSequence<Offset>([
    TweenSequenceItem(
      weight: 1,
      tween: Tween(begin: Offset.zero, end: const Offset(-16, 20)).chain(CurveTween(curve: Curves.easeInOutSine)),
    ),
    TweenSequenceItem(
      weight: 1,
      tween: Tween(begin: const Offset(-16, 20), end: const Offset(12, -12)).chain(CurveTween(curve: Curves.easeInOutSine)),
    ),
    TweenSequenceItem(
      weight: 1,
      tween: Tween(begin: const Offset(12, -12), end: Offset.zero).chain(CurveTween(curve: Curves.easeInOutSine)),
    ),
  ]);

  /// The near layer covers more ground over the same beats, which is what
  /// actually reads as parallax (the two circles drift at different rates).
  static final Animatable<Offset> _nearDrift = TweenSequence<Offset>([
    TweenSequenceItem(
      weight: 1,
      tween: Tween(begin: Offset.zero, end: const Offset(22, -18)).chain(CurveTween(curve: Curves.easeInOutSine)),
    ),
    TweenSequenceItem(
      weight: 1,
      tween: Tween(begin: const Offset(22, -18), end: const Offset(-18, 14)).chain(CurveTween(curve: Curves.easeInOutSine)),
    ),
    TweenSequenceItem(
      weight: 1,
      tween: Tween(begin: const Offset(-18, 14), end: Offset.zero).chain(CurveTween(curve: Curves.easeInOutSine)),
    ),
  ]);

  static final Animatable<double> _iconFloat = TweenSequence<double>([
    TweenSequenceItem(weight: 1, tween: Tween(begin: 0.0, end: -8.0).chain(CurveTween(curve: Curves.easeInOutSine))),
    TweenSequenceItem(weight: 1, tween: Tween(begin: -8.0, end: 0.0).chain(CurveTween(curve: Curves.easeInOutSine))),
  ]);

  @override
  void initState() {
    super.initState();
    // A separate, looping controller for the ambient motion: it keeps the
    // background gently alive for as long as the splash is on screen,
    // instead of being squeezed into (and capped by) the load time.
    _drift = AnimationController(vsync: this, duration: const Duration(milliseconds: 5400))..repeat();
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.store.lang;
    return Scaffold(
      body: Stack(
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFD9786C), Color(0xFF9A3B38), Color(0xFF5C1A1C), Color(0xFF3A0F14)],
                stops: [0, 0.42, 0.78, 1],
              ),
            ),
            child: SizedBox.expand(),
          ),
          // Far layer: smaller drift, so it reads as further back.
          Positioned(
            top: -80,
            right: -90,
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _drift,
                builder: (context, child) => Transform.translate(offset: _farDrift.evaluate(_drift), child: child),
                child: Container(
                  width: 280,
                  height: 280,
                  decoration: const BoxDecoration(color: Color(0x47FFB4A0), shape: BoxShape.circle),
                ),
              ),
            ),
          ),
          // Near layer: bigger drift than the far one, in a different phase,
          // so the two never move in lockstep. That gap is the parallax.
          Positioned(
            bottom: -100,
            left: -110,
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _drift,
                builder: (context, child) => Transform.translate(offset: _nearDrift.evaluate(_drift), child: child),
                child: Container(
                  width: 320,
                  height: 320,
                  decoration: const BoxDecoration(color: Color(0x7350141E), shape: BoxShape.circle),
                ),
              ),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: _drift,
                        builder: (context, child) => Transform.translate(offset: Offset(0, _iconFloat.evaluate(_drift)), child: child),
                        child: Visibility(
                          key: widget.iconKey,
                          visible: !widget.hideIcon,
                          maintainSize: true,
                          maintainAnimation: true,
                          maintainState: true,
                          child: const SplashIcon(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Text(
                      t(lang, 'appName'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700, height: 1.25),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      t(lang, 'splashTag'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xC7FFFFFF), fontSize: 15, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 36),
                    const ClipRRect(
                      borderRadius: BorderRadius.all(Radius.circular(99)),
                      child: LinearProgressIndicator(minHeight: 4, backgroundColor: Color(0x47FFFFFF), color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 28,
            left: 0,
            right: 0,
            child: Text(appVersionLabel, textAlign: TextAlign.center, style: const TextStyle(color: Color(0x9EFFFFFF), fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

class SplashIcon extends StatelessWidget {
  const SplashIcon({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: 128,
        height: 128,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(32),
          boxShadow: const [
            BoxShadow(color: Color(0x47000000), blurRadius: 40, offset: Offset(0, 18)),
            BoxShadow(color: Color(0x1FFFFFFF), spreadRadius: 10),
          ],
        ),
        alignment: Alignment.center,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Image.asset(
            'assets/icons/icon-512.png',
            width: 96,
            height: 96,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stack) => const Icon(Icons.calendar_month, size: 64, color: Color(0xFF9A3B38)),
          ),
        ),
      );
}
