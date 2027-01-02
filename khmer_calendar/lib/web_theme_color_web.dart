import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

String? _lastKey;

void syncWebThemeColor(
  ColorScheme light,
  ColorScheme dark, {
  required ThemeMode mode,
}) {
  try {
    final lightM3 = _hex(light.surfaceContainer);
    final darkM3 = _hex(dark.surfaceContainer);
    final lightBg = _hex(light.surface);
    final darkBg = _hex(dark.surface);
    final platformDark =
        web.window.matchMedia('(prefers-color-scheme: dark)').matches;
    final activeDark = mode == ThemeMode.dark ||
        (mode == ThemeMode.system && platformDark);

    // In system mode keep distinct light/dark M3 colors for each media query.
    // When the user explicitly picks Light or Dark, mirror that M3 color to
    // both media queries so it matches the app even if the OS theme differs.
    final metaLight = mode == ThemeMode.dark ? darkM3 : lightM3;
    final metaDark = mode == ThemeMode.light ? lightM3 : darkM3;
    final bg = activeDark ? darkBg : lightBg;
    final schemeMode = activeDark ? 'dark' : 'light';
    final key = '$metaLight|$metaDark|$bg|$schemeMode';
    if (key == _lastKey) return;
    _lastKey = key;

    final head = web.document.head;
    if (head != null) {
      // Remove any stale untagged or duplicate theme-color tags, then write
      // explicit Light and Dark media-scoped tags with the live M3 color.
      while (true) {
        final existing = web.document.querySelector('meta[name="theme-color"]');
        if (existing == null) break;
        existing.remove();
      }
      _appendThemeMeta(head, metaLight, '(prefers-color-scheme: light)');
      _appendThemeMeta(head, metaDark, '(prefers-color-scheme: dark)');

      _setMeta(head, 'color-scheme', schemeMode);
      _setMeta(
        head,
        'apple-mobile-web-app-status-bar-style',
        activeDark ? 'black-translucent' : 'default',
      );
    }

    void paint(web.Element? el) {
      if (el == null) return;
      (el as web.HTMLElement).style.setProperty('background', bg);
    }

    final root = web.document.documentElement;
    if (root != null) {
      (root as web.HTMLElement).style.setProperty('color-scheme', schemeMode);
      paint(root);
    }
    paint(web.document.body);
  } catch (_) {}
}

void _appendThemeMeta(web.HTMLHeadElement head, String color, String media) {
  final meta = web.document.createElement('meta');
  meta.setAttribute('name', 'theme-color');
  meta.setAttribute('content', color);
  meta.setAttribute('media', media);
  head.append(meta);
}

void _setMeta(web.HTMLHeadElement head, String name, String content) {
  final existing = web.document.querySelector('meta[name="$name"]');
  if (existing != null) {
    existing.setAttribute('content', content);
    return;
  }
  final m = web.document.createElement('meta');
  m.setAttribute('name', name);
  m.setAttribute('content', content);
  head.append(m);
}

String _hex(Color c) {
  final v = c.toARGB32() & 0xFFFFFF;
  return '#${v.toRadixString(16).padLeft(6, '0')}';
}
