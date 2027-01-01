import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

web.AudioContext? _context;
final _buffers = <String, web.AudioBuffer>{};
final _loading = <String>{};
var _listening = false;

web.AudioContext? _open() {
  try {
    return _context ??= web.AudioContext();
  } catch (_) {
    return null;
  }
}

void _unlock() {
  final context = _open();
  if (context == null || context.state == 'running') return;
  try {
    context.resume();
    final source = context.createBufferSource();
    source.buffer = context.createBuffer(1, 1, 22050);
    source.connect(context.destination);
    source.start();
  } catch (_) {}
}

void primeWebAudio() {
  if (_listening) return;
  _listening = true;
  final unlock = ((web.Event _) => _unlock()).toJS;
  for (final type in const ['pointerup', 'touchend', 'mousedown', 'keydown']) {
    web.window.addEventListener(type, unlock, true.toJS);
  }
}

Future<void> playWebSound(String key, Future<Uint8List?> Function() load) async {
  final context = _open();
  if (context == null) return;
  var buffer = _buffers[key];
  if (buffer == null) {
    if (!_loading.add(key)) return;
    try {
      final bytes = await load();
      if (bytes == null) return;
      buffer = await context.decodeAudioData(Uint8List.fromList(bytes).buffer.toJS).toDart;
      _buffers[key] = buffer;
    } catch (e) {
      debugPrint('web sound failed: $e');
      return;
    } finally {
      _loading.remove(key);
    }
  }
  if (context.state != 'running') {
    context.resume();
    return;
  }
  try {
    final source = context.createBufferSource();
    source.buffer = buffer;
    source.connect(context.destination);
    source.start();
  } catch (e) {
    debugPrint('web sound failed: $e');
  }
}
