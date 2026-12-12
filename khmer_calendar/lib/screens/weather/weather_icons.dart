import 'package:flutter/material.dart';

/// Local icon for a WMO weather code (no network needed).
IconData wxMaterialIcon(int code) {
  if (code == 0) return Icons.wb_sunny;
  if (code <= 2) return Icons.partly_cloudy_day;
  if (code == 3) return Icons.cloud;
  if (code <= 48) return Icons.foggy;
  if (code <= 57) return Icons.grain;
  if (code <= 67) return Icons.umbrella;
  if (code <= 77) return Icons.ac_unit;
  if (code <= 82) return Icons.umbrella;
  if (code <= 86) return Icons.cloudy_snowing;
  return Icons.thunderstorm;
}

/// Round icon preview for a weather code.
class WxIcon extends StatelessWidget {
  const WxIcon({super.key, required this.code, this.size = 28, this.color, this.background});
  final int code;
  final double size;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? Theme.of(context).colorScheme.onSecondaryContainer;
    final bg = background ?? Theme.of(context).colorScheme.secondaryContainer;
    return Container(
      width: size * 1.7,
      height: size * 1.7,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: Icon(wxMaterialIcon(code), size: size, color: fg),
    );
  }
}
