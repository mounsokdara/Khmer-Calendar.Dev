import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:path_provider_windows/path_provider_windows.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_windows/shared_preferences_windows.dart';

const kPortableDataFolder = 'userdata';

const kPortableFlagFile = 'portable.flag';

bool _portable = false;
String? _dataDir;

bool get isPortableBuild => _portable;

String? get portableDataDir => _dataDir;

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
    final probe = File('$root${sep}write-test.tmp')..writeAsStringSync('ok');
    probe.deleteSync();

    final provider = _PortablePathProvider(root);
    _bringOldData(await PathProviderWindows().getApplicationSupportPath(), root);
    PathProviderPlatform.instance = provider;
    final prefs = SharedPreferencesStorePlatform.instance;
    if (prefs is SharedPreferencesWindows) prefs.pathProvider = provider;
    _portable = true;
    _dataDir = root;
  } catch (e) {
    debugPrint('portable mode off: $e');
  }
}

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
