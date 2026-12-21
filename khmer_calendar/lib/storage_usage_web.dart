import 'dart:js_interop';

@JS('__khmerStorage.cacheBytes')
external JSPromise<JSAny?> _cacheBytes();

@JS('__khmerStorage.clearCache')
external JSPromise<JSAny?> _clearCache();

int _parse(JSAny? v) {
  try {
    if (v == null) return 0;
    return int.tryParse((v as JSString).toDart) ?? 0;
  } catch (_) {
    return 0;
  }
}

Future<int> cacheBytes() async {
  try {
    return _parse(await _cacheBytes().toDart);
  } catch (_) {
    return 0;
  }
}

Future<int> clearCacheFiles() async {
  try {
    return _parse(await _clearCache().toDart);
  } catch (_) {
    return 0;
  }
}

Future<int> userFilesBytes() async => 0;
