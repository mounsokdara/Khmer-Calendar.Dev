import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:path_provider_windows/path_provider_windows.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_windows/shared_preferences_windows.dart';

/// Name of the data folder that sits next to khmer_calendar.exe in portable mode.
/// (Not "data": Flutter already uses that folder for app.so and the assets.)
const kPortableDataFolder = 'userdata';

/// Create a file with this name next to the exe to force portable mode even in an installed copy.
const kPortableFlagFile = 'portable.flag';

bool _portable = false;
String? _dataDir;

/// True when the app keeps all its data inside its own folder.
bool get isPortableBuild => _portable;

/// Folder that holds the app data in portable mode, or null when not portable.
String? get portableDataDir => _dataDir;

/// Portable = Windows release build that the setup wizard did not install. The wizard always
/// leaves uninstall.exe (older versions: unins000.exe) in the app folder, the plain zip never does.
/// Run this first thing in main(), before anything reads SharedPreferences.
Future<void> setupPortableStorage() async {
  if (kIsWeb || !Platform.isWindows || kDebugMode) return;
  try {
    final exeDir = File(Platform.resolvedExecutable).parent;
    final sep = Platform.pathSeparator;
    final forced = File('${exeDir.path}$sep$kPortableFlagFile').existsSync();
    final installed = exeDir
        .listSync(followLinks: false)
        .whereType<File>()
        .any((f) => RegExp(r'^(uninstall|unins\d+)\.exe$', caseSensitive: false)
            .hasMatch(f.uri.pathSegments.last));
    if (installed && !forced) return;

    final root = '${exeDir.path}$sep$kPortableDataFolder';
    Directory(root).createSync(recursive: true);
    // Make sure the folder is really writable (for example not a read-only DVD or Program Files).
    final probe = File('$root${sep}write-test.tmp')..writeAsStringSync('ok');
    probe.deleteSync();

    final provider = _PortablePathProvider(root);
    _bringOldData(await PathProviderWindows().getApplicationSupportPath(), root);
    PathProviderPlatform.instance = provider;
    // The settings plugin keeps its own path provider and ignores the line above.
    final prefs = SharedPreferencesStorePlatform.instance;
    if (prefs is SharedPreferencesWindows) prefs.pathProvider = provider;
    _portable = true;
    _dataDir = root;
  } catch (e) {
    // Cannot write next to the exe: fall back to the normal per-user folders.
    debugPrint('portable mode off: $e');
  }
}

/// Earlier portable builds saved settings in %APPDATA%: copy them over once.
void _bringOldData(String? old, String root) {
  if (old == null) return;
  final sep = Platform.pathSeparator;
  final target = File('$root${sep}shared_preferences.json');
  final source = File('$old${sep}shared_preferences.json');
  try {
    if (!target.existsSync() && source.existsSync()) source.copySync(target.path);
  } catch (e) {
    debugPrint('old settings not copied: $e');
  }
}

/// Same as the normal Windows provider, but the folders the app writes to live in [root].
/// SharedPreferences (shared_preferences.json), the weather cache, the custom sound and the update
/// stamp all come through these three calls.
class _PortablePathProvider extends PathProviderWindows {
  _PortablePathProvider(this.root);
  final String root;

  Future<String> _dir(String name) async {
    final p = name.isEmpty ? root : '$root${Platform.pathSeparator}$name';
    await Directory(p).create(recursive: true);
    return p;
  }

  @override
  Future<String?> getApplicationSupportPath() => _dir('');

  @override
  Future<String?> getApplicationCachePath() => _dir('cache');

  @override
  Future<String?> getApplicationDocumentsPath() => _dir('documents');
}
