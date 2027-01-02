import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

String? _lastHex;
String? _lastMode;

void syncWebThemeColor(ColorScheme scheme) {
  try {
    final hex = _hex(scheme.surface);
    final isDark = scheme.brightness == Brightness.dark;
    final mode = isDark ? 'dark' : 'light';
    if (hex == _lastHex && mode == _lastMode) return;
    _lastHex = hex;
    _lastMode = mode;

    // Replace existing theme-color meta tags so Chrome Android and Safari
    // immediately repaint the browser toolbar instead of keeping a stale cache.
    final head = web.document.head;
    if (head != null) {
      while (true) {
        final existing = web.document.querySelector('meta[name="theme-color"]');
        if (existing == null) break;
        existing.remove();
      }
      final meta = web.document.createElement('meta');
      meta.setAttribute('name', 'theme-color');
      meta.setAttribute('content', hex);
      head.append(meta);

      _setMeta(head, 'color-scheme', mode);
      _setMeta(
        head,
        'apple-mobile-web-app-status-bar-style',
        isDark ? 'black-translucent' : 'default',
      );
    }

    void paint(web.Element? el) {
      if (el == null) return;
      (el as web.HTMLElement).style.setProperty('background', hex);
    }

    final root = web.document.documentElement;
    if (root != null) {
      (root as web.HTMLElement).style.setProperty('color-scheme', mode);
      paint(root);
    }
    paint(web.document.body);
  } catch (_) {}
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
