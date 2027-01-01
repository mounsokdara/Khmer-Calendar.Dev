import 'dart:js_interop';

@JS('window.__khmerHapticsTick')
external JSBoolean? _webHapticTick();

@JS('window.__khmerCanVibrate')
external JSBoolean? _webCanVibrate();

bool platformCanVibrate() {
  try {
    return _webCanVibrate()?.toDart ?? false;
  } catch (_) {
    return false;
  }
}

Future<void> platformHapticTick() async {
  try {
    _webHapticTick();
  } catch (_) {

  }
}
