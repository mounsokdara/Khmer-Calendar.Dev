import 'dart:js_interop';

import 'package:flutter/material.dart';

@JS('window.__khmerThemeColor.sync')
external void _syncWebThemeColor(
  JSString lightColor,
  JSString darkColor,
  JSString lightBg,
  JSString darkBg,
  JSString mode,
);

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
    final modeName = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    final key = '$lightM3|$darkM3|$lightBg|$darkBg|$modeName';
    if (key == _lastKey) return;
    _lastKey = key;
    _syncWebThemeColor(
      lightM3.toJS,
      darkM3.toJS,
      lightBg.toJS,
      darkBg.toJS,
      modeName.toJS,
    );
  } catch (_) {}
}

String _hex(Color c) {
  final v = c.toARGB32() & 0xFFFFFF;
  return '#${v.toRadixString(16).padLeft(6, '0')}';
}
