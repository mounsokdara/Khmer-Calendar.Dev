import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calendar/chhankitek.dart' show khmerNum;
import 'i18n.dart';
import 'storage_usage.dart';
import 'store.dart';
import 'weather.dart' show clearWeatherMemoryCache;

class StorageStats {
  const StorageStats({required this.dataBytes, required this.cacheBytes});

  final int dataBytes;

  final int cacheBytes;

  int get totalBytes => dataBytes + cacheBytes;
}

int _valueBytes(Object? v) {
  if (v is String) return utf8.encode(v).length;
  if (v is List) {
    var n = 0;
    for (final s in v) {
      n += _valueBytes(s);
    }
    return n;
  }
  if (v is bool) return 1;
  if (v is int || v is double) return 8;
  return 0;
}

Future<int> _prefsBytes() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    var n = 0;
    for (final k in prefs.getKeys()) {
      n += utf8.encode(k).length + _valueBytes(prefs.get(k));
    }
    return n;
  } catch (_) {
    return 0;
  }
}

Future<StorageStats> loadStorageStats() async {
  final r = await Future.wait<int>([_prefsBytes(), userFilesBytes(), cacheBytes()]);
  return StorageStats(dataBytes: r[0] + r[1], cacheBytes: r[2]);
}

Future<int> clearAppCache() async {
  final freed = await clearCacheFiles();
  try {
    final images = PaintingBinding.instance.imageCache;
    images.clear();
    images.clearLiveImages();
  } catch (_) {}
  clearWeatherMemoryCache();
  return freed;
}

/// Removes every key the app saved in SharedPreferences: settings, events,
/// haptics mode, the release-notes cache and older storage versions.
Future<void> clearAllStoredPrefs() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  } catch (_) {}
}

int reminderCount(AppStore store) => store.events.where((e) => (e.reminderDate ?? '').isNotEmpty || e.reminders.isNotEmpty).length;

String formatCount(int n, Lang lang) => lang == Lang.en ? '$n' : khmerNum(n);

String formatBytes(int bytes, Lang lang) {
  const units = ['B', 'KB', 'MB', 'GB'];
  var v = bytes < 0 ? 0.0 : bytes.toDouble();
  var u = 0;
  while (v >= 1024 && u < units.length - 1) {
    v /= 1024;
    u++;
  }
  final s = u == 0 ? '${v.round()}' : (v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1));
  return '${lang == Lang.en ? s : khmerNum(s)} ${units[u]}';
}
