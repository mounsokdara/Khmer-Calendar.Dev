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
    // Gaps under the Flutter canvas (e.g. browser chrome / overscroll) use body background.
    final body = web.document.body;
    if (body != null) {
      body.style.setProperty('background', hex);
    }
    final root = web.document.documentElement;
    if (root != null) {
      root.style.setProperty('background', hex);
    }
    final boot = web.document.getElementById('boot');
    if (boot != null) {
      (boot as web.HTMLElement).style.setProperty('background', hex);
    }
  } catch (_) {}
}

String _hex(Color c) {
  final v = c.toARGB32() & 0xFFFFFF;
  return '#${v.toRadixString(16).padLeft(6, '0')}';
}
