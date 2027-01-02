import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/services.dart';

import '../../i18n.dart';
import '../../theme.dart';
import '../../weather.dart';
import '../../widgets/overlay_page.dart';
import '../../widgets/scale_open.dart';
import 'cloud_photo.dart';
import 'weather_icons.dart';

class CityDetailPage extends StatefulWidget {
  const CityDetailPage({super.key, required this.lang, required this.city, required this.snap});
  final Lang lang;
  final City city;
  final WeatherSnap? snap;

  @override
  State<CityDetailPage> createState() => _CityDetailPageState();
}

class _CityDetailPageState extends State<CityDetailPage> {
  static final _schemeMem = <String, ColorScheme>{};
  static Color? _seedKey;
  static ColorScheme? _seedScheme;

  ColorScheme? _scheme;
  Animation<double>? _routeAnim;
  bool _tintStarted = false;

  @override
  void initState() {
    super.initState();
    final cachedUrl = cachedCityPhotoUrl(widget.city);
    if (cachedUrl != null) _scheme = _schemeMem[cachedUrl];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_scheme != null || _tintStarted) return;
    final anim = context.getInheritedWidgetOfExactType<ScaleOpenScope>()?.animation ?? ModalRoute.of(context)?.animation;
    if (anim == null || anim.isCompleted) {
      _startTint();
      return;
    }
    if (_routeAnim != anim) {
      _routeAnim?.removeStatusListener(_onRouteStatus);
      _routeAnim = anim;
      anim.addStatusListener(_onRouteStatus);
    }
  }

  void _onRouteStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _routeAnim?.removeStatusListener(_onRouteStatus);
      _routeAnim = null;
      _startTint();
    }
  }

  void _startTint() {
    if (_tintStarted || _scheme != null) return;
    _tintStarted = true;
    cityPhotoUrl(widget.city).then((u) {
      if (!mounted || u == null || u.isEmpty) return;
      final hit = _schemeMem[u];
      if (hit != null) {
        setState(() => _scheme = hit);
        return;
      }
      _tint(u);
    });
  }

  Future<void> _tint(String url) async {
    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: ResizeImage(NetworkImage(url), width: 64, height: 64),
        brightness: Brightness.dark,
      );
      _schemeMem[url] = scheme;
      if (mounted) setState(() => _scheme = scheme);
    } catch (_) {}
  }

  @override
  void dispose() {
    _routeAnim?.removeStatusListener(_onRouteStatus);
    super.dispose();
  }

  ColorScheme _fallback(Color seed) {
    if (_seedKey != seed || _seedScheme == null) {
      _seedKey = seed;
      _seedScheme = ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark);
    }
    return _seedScheme!;
  }

  @override
  Widget build(BuildContext context) {
    final app = Theme.of(context);
    final base = _scheme ?? _fallback(app.colorScheme.primary);
    final cs = base.copyWith(onSurface: Colors.white, onSurfaceVariant: Colors.white70, primary: Colors.white);
    final lang = widget.lang;
    final km = lang != Lang.en;
    final snap = widget.snap;
    final city = widget.city;
    return Theme(
      data: app.copyWith(
        colorScheme: cs,
        textTheme: app.textTheme.apply(bodyColor: Colors.white, displayColor: Colors.white),
        listTileTheme: app.listTileTheme.copyWith(textColor: Colors.white, iconColor: Colors.white),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CloudPhoto(city: city),
          const ColoredBox(color: Colors.black38),
          Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              foregroundColor: Colors.white,
              systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarContrastEnforced: false,
              ),
              title: Text(km ? city.name : city.nameEn, style: const TextStyle(color: Colors.white)),
            ),
            body: SingleChildScrollView(
              child: SafeArea(
                top: false,
                child: ContentWidth(
                  maxWidth: 640,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    child: snap == null
                        ? Text(t(lang, 'weatherError'), style: const TextStyle(color: Colors.white))
                        : Builder(builder: (context) => _body(context, cs, snap)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, ColorScheme cs, WeatherSnap snap) {
    final lang = widget.lang;
    final km = lang != Lang.en;
    final text = Theme.of(context).textTheme;
    final meta = wmoOf(snap.code);
    Widget stat(IconData icon, String label, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(18)),
            child: Column(
              children: [
                Icon(icon, size: 20, color: cs.primary),
                const SizedBox(height: 4),
                Text(value, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
              ],
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${snap.temp}°', style: text.displayLarge?.copyWith(fontWeight: FontWeight.w600)),
                  Text(km ? meta.km : meta.en, style: text.titleMedium),
                  Text('${snap.high}° / ${snap.low}°', style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                ],
              ),
            ),
            WxIcon(code: snap.code, size: 44, color: Colors.white, background: Colors.white.withValues(alpha: 0.14)),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            stat(Icons.water_drop_outlined, t(lang, 'humidity'), '${snap.humidity}%'),
            const SizedBox(width: 8),
            stat(Icons.air, t(lang, 'wind'), '${snap.wind.round()} ${t(lang, 'kmh')}'),
            const SizedBox(width: 8),
            stat(Icons.wb_sunny_outlined, t(lang, 'uv'), '${snap.uv.round()}'),
            const SizedBox(width: 8),
            stat(Icons.thermostat, t(lang, 'feels'), '${snap.apparent}°'),
          ],
        ),
        const SizedBox(height: 20),
        Text(t(lang, 'hourly'), style: text.titleMedium),
        const SizedBox(height: 8),
        SizedBox(
          height: 104,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final h in snap.hourly)
                Container(
                  width: 64,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(18)),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(h.time.substring(11, 16), style: text.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Icon(wxMaterialIcon(h.code), size: 26, color: cs.primary),
                      const SizedBox(height: 4),
                      Text('${h.temp}°', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(t(lang, 'weekly'), style: text.titleMedium),
        const SizedBox(height: 8),
        for (final d in snap.daily)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(18)),
            child: ListTile(
              leading: Icon(wxMaterialIcon(d.code), color: cs.primary),
              title: Text(d.date),
              subtitle: Text(km ? wmoOf(d.code).km : wmoOf(d.code).en),
              trailing: Text('${d.high}° / ${d.low}°', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            ),
          ),
      ],
    );
  }
}
