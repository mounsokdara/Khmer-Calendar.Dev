import 'package:flutter/material.dart';

import '../i18n.dart';
import '../store.dart';
import '../theme.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key, required this.store});
  final AppStore store;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with TickerProviderStateMixin {
  late final AnimationController _bar;
  late final AnimationController _drift;
  String _file = 'fonts/KantumruyPro.ttf';

  static const _files = [
    'fonts/KantumruyPro.ttf',
    'icons/icon-512.png',
    'weather/phnom-penh.jpg',
    'zodiac/rat.svg',
    'calendar/chhankitek',
  ];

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
    _bar = AnimationController(vsync: this, duration: const Duration(milliseconds: 720))..forward();
    _bar.addListener(() {
      final i = (_bar.value * (_files.length - 1)).floor().clamp(0, _files.length - 1);
      if (_files[i] != _file) setState(() => _file = _files[i]);
    });
    // A separate, looping controller for the ambient motion: it keeps the
    // background gently alive for as long as the splash is on screen,
    // instead of being squeezed into (and capped by) the load time.
    _drift = AnimationController(vsync: this, duration: const Duration(milliseconds: 5400))..repeat();
  }

  @override
  void dispose() {
    _bar.dispose();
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
                        child: Container(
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
                              errorBuilder: (context, error, stack) {
                                return const Icon(Icons.calendar_month, size: 64, color: Color(0xFF9A3B38));
                              },
                            ),
                          ),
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
                    // Only this bit needs to rebuild every tick, so it is the
                    // only bit inside an AnimatedBuilder(animation: _bar) now:
                    // the rest of the page used to get rebuilt on every frame
                    // of the bar too, which is the main reason it felt janky.
                    AnimatedBuilder(
                      animation: _bar,
                      builder: (context, _) {
                        final pct = (_bar.value * 100).round();
                        return Column(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: _bar.value.clamp(0.04, 1),
                                minHeight: 4,
                                backgroundColor: const Color(0x47FFFFFF),
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _file,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Color(0xB8FFFFFF), fontSize: 12),
                            ),
                            Text('$pct%', style: const TextStyle(color: Color(0xE0FFFFFF), fontSize: 13, fontWeight: FontWeight.w600)),
                          ],
                        );
                      },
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
