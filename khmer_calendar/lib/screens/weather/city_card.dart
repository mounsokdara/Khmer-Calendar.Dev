import 'package:flutter/material.dart';

import '../../i18n.dart';
import '../../weather.dart';
import 'cloud_photo.dart';
import 'weather_icons.dart';

class CityCard extends StatelessWidget {
  const CityCard({
    required this.city,
    required this.snap,
    required this.error,
    required this.lang,
    required this.onOpen,
  });
  final City city;
  final WeatherSnap? snap;
  final bool error;
  final Lang lang;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final meta = snap == null ? null : wmoOf(snap!.code);
    final km = lang != Lang.en;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onOpen,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CloudPhoto(city: city),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black54],
                  ),
                ),
              ),
              if (snap != null)
                Positioned(
                  top: 12,
                  right: 12,
                  child: WxIcon(
                    code: snap!.code,
                    size: 26,
                    color: Colors.white,
                    background: Colors.black38,
                  ),
                ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 14,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            km ? city.name : city.nameEn,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            error ? t(lang, 'weatherError') : (snap == null ? t(lang, 'loading') : (km ? meta!.km : meta!.en)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70),
                          ),
                          if (snap != null)
                            Text('${snap!.high}° / ${snap!.low}°', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                    ),
                    Text(
                      snap == null ? '-' : '${snap!.temp}°',
                      style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
