import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../theme.dart' show appFdroidUrl, appIsFdroid, appVersion;
import '../../theme.dart' as theme show appBuildNumber;
import '../../web_refresh.dart';
import 'update_types.dart' show updateRepo, updateVersionFileUrl;

const currentAppVersion = appVersion;
const latestReleaseUrl = 'https://github.com/$updateRepo/releases/latest';

class UpdateInfo {
  const UpdateInfo({required this.version, required this.url, this.build});
  final String version;
  final String url;

  final int? build;
}

const versionFileUrl = updateVersionFileUrl;

String? parseVersionName(String text) {
  final m = RegExp(r'^\s*versionName\s*=\s*(\S+)\s*$', multiLine: true).firstMatch(text);
  return m?.group(1);
}

Future<UpdateInfo?> checkForAppUpdate() async {
  final response = await http
      .get(Uri.parse('$versionFileUrl?cb=${DateTime.now().millisecondsSinceEpoch}'))
      .timeout(const Duration(seconds: 8));
  if (response.statusCode != 200) return null;
  final latest = parseVersionName(response.body);
  if (latest == null) return null;
  final c = _compareVersions(latest, currentAppVersion);
  if (c < 0) return null;
  final code = _parseVersionCode(response.body);
  if (c == 0) {
    if (code == null || code <= theme.appBuildNumber) return null;
  }
  return UpdateInfo(version: latest, url: appIsFdroid ? appFdroidUrl : latestReleaseUrl, build: code);
}

Future<UpdateInfo?> checkForWebUpdate() async {
  final deployed = await deployedWebVersion();
  if (deployed == null || deployed.isEmpty) return null;
  if (_compareVersions(deployed, currentAppVersion) <= 0) return null;
  return UpdateInfo(version: deployed, url: '');
}

int? _parseVersionCode(String text) {
  final m = RegExp(r'^\s*versionCode\s*=\s*(\d+)\s*$', multiLine: true).firstMatch(text);
  return m == null ? null : int.tryParse(m.group(1)!);
}

int _compareVersions(String a, String b) {
  final aa = _parts(a);
  final bb = _parts(b);
  for (var i = 0; i < aa.length || i < bb.length; i++) {
    final c = (i < aa.length ? aa[i] : 0).compareTo(i < bb.length ? bb[i] : 0);
    if (c != 0) return c;
  }
  return 0;
}

List<int> _parts(String value) {
  final match = RegExp(r'^\s*v?(\d+(?:\.\d+)*)').firstMatch(value);
  if (match == null) return const [0];
  return [for (final p in match.group(1)!.split('.')) int.tryParse(p) ?? 0];
}

Future<bool> openLatestRelease([String? url]) {
  return launchUrl(
    Uri.parse(url ?? latestReleaseUrl),
    mode: LaunchMode.externalApplication,
  );
}
