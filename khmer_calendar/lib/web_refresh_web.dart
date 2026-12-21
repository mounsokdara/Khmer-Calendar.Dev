import 'dart:js_interop';

@JS('__khmerRefresh.deployedVersion')
external JSPromise<JSAny?> _deployedVersion();

@JS('__khmerRefresh.cleanAndReload')
external JSPromise<JSAny?> _cleanAndReload();

Future<String?> deployedWebVersion() async {
  try {
    final v = await _deployedVersion().toDart;
    return v == null ? null : (v as JSString).toDart;
  } catch (_) {
    return null;
  }
}

Future<void> cleanAndReloadWeb() async {
  try {
    await _cleanAndReload().toDart;
  } catch (_) {}
}
