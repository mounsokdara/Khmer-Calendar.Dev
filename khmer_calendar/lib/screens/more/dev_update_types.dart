const updateRepo = String.fromEnvironment('UPDATE_REPO', defaultValue: 'mounsokdara/Khmer-Calendar.Dev');

const updateVersionFileUrl = 'https://raw.githubusercontent.com/$updateRepo/main/version.txt';

String updateReleasePageUrl(String versionName) =>
    'https://github.com/$updateRepo/releases/tag/v$versionName';

enum UpdateKind {
  newerVersion,

  upToDate,

  aheadOfRelease,
}

class UpdateBuild {
  const UpdateBuild({
    required this.versionName,
    required this.package,
    required this.assetName,
    required this.url,
    required this.size,
    required this.builtAt,
    required this.sha,
    required this.kind,
    this.installedVersion = '',
    this.remoteBuildNumber,
    this.updaterName = '',
    this.updaterUrl = '',
  });

  final String versionName;
  final String package;
  final String assetName;
  final String url;
  final int size;
  final DateTime builtAt;
  final String sha;
  final UpdateKind kind;

  final String installedVersion;

  final int? remoteBuildNumber;

  bool get isNewer => kind == UpdateKind.newerVersion;

  final String updaterName;

  final String updaterUrl;
}

enum UpdateInstallResult {
  started,
  needsPermission,
  notWritable,
  failed,
}

class UpdateException implements Exception {
  const UpdateException(this.message);
  final String message;
  @override
  String toString() => message;
}

class UpdateCancelled implements Exception {
  const UpdateCancelled();
}

class UpdateFailure {
  const UpdateFailure({required this.reason, this.files = const [], this.processes = const [], this.detail = ''});

  final String reason;
  final List<String> files;
  final List<String> processes;
  final String detail;

  bool get isLocked => reason == 'locked';
}

class AppInstance {
  const AppInstance(this.name, this.id);
  final String name;
  final int id;
  @override
  String toString() => '$name ($id)';
}
