import 'dart:async';

import 'package:flutter/material.dart';

import '../custom_components/slide_snackbar.dart';
import '../home_screen.dart';
import '../i18n.dart';
import '../location.dart';
import '../net.dart';
import '../store.dart';
import '../theme.dart';
import '../weather.dart';
import '../widgets/overlay_page.dart';
import '../widgets/scale_open.dart';
import '../widgets/swipe_delete.dart';
import 'weather/add_city_sheet.dart';
import 'weather/city_card.dart';
import 'weather/city_detail_page.dart';
import 'weather/weather_offline.dart';

class WeatherPage extends StatefulWidget {
  const WeatherPage({super.key, required this.store});
  final AppStore store;

  @override
  State<WeatherPage> createState() => _WeatherPageState();
}

class _WeatherPageState extends State<WeatherPage> {
  static final _err = <String, String>{};
  Map<String, WeatherSnap> get _cache => weatherSnapMem;
  bool _loading = false;
  bool _gpsBusy = false;

  @override
  void initState() {
    super.initState();
    NetStatus.online.addListener(_onStore);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh();
    });
  }

  @override
  void dispose() {
    NetStatus.online.removeListener(_onStore);
    super.dispose();
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  bool _again = false;

  Future<void> _refresh() async {
    if (NetStatus.isOffline) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (_loading) {
      _again = true;
      return;
    }
    setState(() => _loading = true);
    final ids = List<String>.of(widget.store.weatherCities);
    await Future.wait(ids.map((id) async {
      final city = cityById(id);
      if (city == null) return;
      try {
        _cache[id] = await fetchWeather(city);
        _err.remove(id);
      } catch (_) {
        _err[id] = 'fail';
      }
      if (mounted) setState(() {});
    }));
    if (mounted) setState(() => _loading = false);
    unawaited(pushWeatherList(widget.store, _cache));
    if (_again && mounted) {
      _again = false;
      unawaited(_refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    return WatchStore(
      store: widget.store,
      builder: (context, store) {
        final lang = store.lang;
        if (NetStatus.isOffline) {
          return WeatherOffline(
            lang: lang,
            onRetry: () {
              setState(() {});
              _refresh();
            },
          );
        }
        return Column(
      children: [
        ContentWidth(
          child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
          child: Row(
            children: [
              Expanded(child: Text(t(lang, 'weather'), style: Theme.of(context).textTheme.headlineSmall)),
              IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
              IconButton(
                tooltip: t(lang, 'addCity'),
                onPressed: () => _addCity(context),
                icon: const Icon(Icons.add),
              ),
              IconButton(
                tooltip: t(lang, 'permLocation'),
                onPressed: _gpsBusy ? null : _nearMe,
                icon: _gpsBusy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location),
              ),
            ],
          ),
          ),
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: store.weatherCities.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(t(lang, 'noCity'), textAlign: TextAlign.center),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: LayoutBuilder(
                    builder: (ctx, box) {
                      final w = box.maxWidth > contentMaxWidth ? contentMaxWidth : box.maxWidth;
                      final side = (box.maxWidth - w) / 2;
                      return GridView.builder(
                        padding: EdgeInsets.fromLTRB(16 + side, 16, 16 + side, 16),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: w >= mediumBreak ? 2 : 1,
                          mainAxisExtent: 168,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                        ),
                        itemCount: store.weatherCities.length,
                        itemBuilder: (ctx, i) {
                          final id = store.weatherCities[i];
                          final city = cityById(id);
                          if (city == null) return const SizedBox.shrink();
                          final snap = _cache[id];
                          final err = _err[id];
                          return swipeToDelete(
                            context: context,
                            key: 'wx-$id',
                            lang: lang,
                            onDelete: () {
                              final name = lang == Lang.km ? city.name : city.nameEn;
                              store.removeWeatherCity(id);
                              SlideSnackBar.show(
                                context,
                                message: t(lang, 'cityRemoved').replaceAll('{name}', name),
                                behavior: SnackBarBehavior.floating,
                              );
                            },
                            child: ScaleOpenCard(
                              group: CityDetailPage,
                              page: CityDetailPage(lang: lang, city: city, snap: snap),
                              closed: (open) => CityCard(
                                city: city,
                                snap: snap,
                                error: err != null,
                                lang: lang,
                                onOpen: () {
                                  open();
                                  unawaited(Future<void>.microtask(() => pushWeatherList(widget.store, _cache, selectId: id)));
                                },
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
        ),
      ],
        );
      },
    );
  }

  Future<void> _addCity(BuildContext context) =>
      showAddCitySheet(context, store: widget.store, onAdded: _refresh);

  Future<void> _nearMe() async {
    setState(() => _gpsBusy = true);
    final r = await requestNearbyCity(widget.store);
    if (!mounted) return;
    setState(() => _gpsBusy = false);
    if (!context.mounted) return;
    showGpsSnack(context, widget.store.lang, r);
    if (r == GpsResult.added || r == GpsResult.already) await _refresh();
  }
}
