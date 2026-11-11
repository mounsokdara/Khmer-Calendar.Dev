import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _ch = MethodChannel('khmer.windows');

const kWindowsAumid = 'MounSokdara.KhmerCalendar';
const kWindowsAppName = 'Khmer Calendar';

bool get _isWindows =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

/// Registers AppUserModelId + Start Menu shortcut so Windows toasts show the
/// correct app name/icon (works for unpackaged builds, no admin needed).
Future<bool> registerWindowsNotifyApp({
  String appName = kWindowsAppName,
  String aumid = kWindowsAumid,
  String? iconPath,
}) async {
  if (!_isWindows) return false;
  try {
    final r = await _ch.invokeMethod<bool>('registerNotifyApp', {
      'appName': appName,
      'aumid': aumid,
      if (iconPath != null && iconPath.isNotEmpty) 'iconPath': iconPath,
    });
    return r == true;
  } on MissingPluginException {
    return false;
  } catch (e) {
    debugPrint('registerWindowsNotifyApp: $e');
    return false;
  }
}

/// Runs a PowerShell script hidden. Returns true if the process started and
/// finished within the native timeout (~20s).
Future<bool> runWindowsPowerShell(String script) async {
  if (!_isWindows) return false;
  if (script.trim().isEmpty) return false;
  try {
    final r = await _ch.invokeMethod<bool>('runPowerShell', {
      'script': script,
    });
    return r == true;
  } on MissingPluginException {
    return false;
  } catch (e) {
    debugPrint('runWindowsPowerShell: $e');
    return false;
  }
}

/// Example helper matching the common "custom toast app" PowerShell pattern,
/// but using HKCU (no admin) and the app's real AUMID.
Future<bool> setupWindowsToastIdentity() => registerWindowsNotifyApp();
