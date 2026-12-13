import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../i18n.dart';
import '../../theme.dart';
import '../../weather.dart';
import '../../widgets/overlay_page.dart';
import 'cloud_photo.dart';
import 'weather_icons.dart';

/// Opens the city weather as a full screen page.
Future<void> openCityDetail(
  BuildContext context, {
  required Lang lang,
  required City city,
  required WeatherSnap? snap,
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute(builder: (_) => CityDetailPage(lang: lang, city: city, snap: snap)),
  );
}

class CityDetailPage extends StatefulWidget {
  const CityDetailPage({super.key, required this.lang, required this.city, required this.snap});
  final Lang lang;
  final City city;
  final WeatherSnap? snap;

  @override
  State<CityDetailPage> createState() => _CityDetailPageState();
}

class _CityDetailPageState extends State<CityDetailPage> {
  String? _url;
  Brightness? _tintedFor;
  ColorScheme? _scheme;

  @override
  void initState() {
    super.initState();
    cityPhotoUrl(widget.city).then((u) {
      if (!mounted) return;
      _url = u;
      _tint();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tint();
  }

  /// Color scheme from the city photo, in the app's light or dark mode.
  Future<void> _tint() async {
    final url = _url;
    if (url == null || url.isEmpty) return;
    final mode = Theme.of(context).brightness;
    if (_tintedFor == mode && _scheme != null) return;
    _tintedFor = mode;
    try {
      final scheme = await ColorScheme.fromImageProvider(provider: NetworkImage(url), brightness: mode);
      if (mounted) setState(() => _scheme = scheme);
    } catch (_) {
      // Keep the app colors when the photo can not be read.
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = Theme.of(context);
    final cs = _scheme ?? app.colorScheme;
    final bg = Color.lerp(app.colorScheme.surface, cs.surfaceContainerHigh, 0.85) ?? cs.surface;
    final lang = widget.lang;
    final km = lang != Lang.en;
    final snap = widget.snap;
    final city = widget.city;
    return Theme(
      data: app.copyWith(colorScheme: cs, scaffoldBackgroundColor: bg),
      child: Scaffold(
        backgroundColor: bg,
        body: CustomScrollView(
          slivers: [
            SliverLayoutBuilder(
              builder: (context, sliver) {
                // White over the photo, theme color once the bar has collapsed.
                final onPhoto = sliver.scrollOffset < 240 - kToolbarHeight - MediaQuery.paddingOf(context).top;
                return SliverAppBar(
                  pinned: true,
                  expandedHeight: 240,
                  backgroundColor: bg,
                  surfaceTintColor: Colors.transparent,
                  foregroundColor: onPhoto ? Colors.white : cs.onSurface,
                  systemOverlayStyle: onPhoto ? SystemUiOverlayStyle.light : null,
                  title: Text(
                    km ? city.name : city.nameEn,
                    style: TextStyle(color: onPhoto ? Colors.white : cs.onSurface),
                  ),
                  flexibleSpace: FlexibleSpaceBar(
                    collapseMode: CollapseMode.parallax,
                    background: Stack(
                      fit: StackFit.expand,
                      children: [
                        CloudPhoto(city: city),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              // Dark shade at the top keeps the white title readable on any photo.
                              stops: const [0, 0.4, 0.5, 1],
                              colors: [Colors.black54, Colors.transparent, Colors.transparent, bg],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            SliverToBoxAdapter(
              child: SafeArea(
                top: false,
                child: ContentWidth(
                  maxWidth: 640,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    child: snap == null ? Text(t(lang, 'weatherError')) : _body(context, cs, snap),
                  ),
                ),
              ),
            ),
          ],
        ),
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
            decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(18)),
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
            WxIcon(code: snap.code, size: 44, color: cs.onPrimaryContainer, background: cs.primaryContainer),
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
                  decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(18)),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(h.time.substring(11, 16), style: text.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Icon(wxMaterialIcon(h.code), size: 26, color: cs.primary),
                      const SizedBox(height: 4),
                      Text('${h.temp}°', style: const TextStyle(fontWeight: FontWeight.w700)),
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
            decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(18)),
            child: ListTile(
              leading: Icon(wxMaterialIcon(d.code), color: cs.primary),
              title: Text(d.date),
              subtitle: Text(km ? wmoOf(d.code).km : wmoOf(d.code).en),
              trailing: Text('${d.high}° / ${d.low}°', style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
      ],
    );
  }
}
