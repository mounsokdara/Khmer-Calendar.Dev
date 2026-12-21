/// Web (and any platform without dart:io): never portable.
bool get isPortableBuild => false;

/// Folder that holds the app data in portable mode, or null when not portable.
String? get portableDataDir => null;

Future<void> setupPortableStorage() async {}
