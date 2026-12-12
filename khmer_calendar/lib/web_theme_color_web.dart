import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

void syncWebThemeColor(ColorScheme scheme) {
  try {
    final hex = _hex(scheme.surface);
    final meta = web.document.querySelector('meta[name="theme-color"]');
    if (meta != null) {
      meta.setAttribute('content', hex);
    } else {
      final m = web.document.createElement('meta');
      m.setAttribute('name', 'theme-color');
      m.setAttribute('content', hex);
      web.document.head?.append(m);
    }
    // package:web: style lives on HTMLElement, not Element.
    void paint(web.Element? el) {
      if (el == null) return;
      (el as web.HTMLElement).style.setProperty('background', hex);
    }

    paint(web.document.body);
    paint(web.document.documentElement);
    paint(web.document.getElementById('boot'));
  } catch (_) {}
}

String _hex(Color c) {
  final v = c.toARGB32() & 0xFFFFFF;
  return '#${v.toRadixString(16).padLeft(6, '0')}';
}
