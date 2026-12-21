// Portable mode: on Windows, a build that was NOT set up by the installer keeps its data in the
// "userdata" folder next to khmer_calendar.exe instead of %APPDATA% / %LOCALAPPDATA%.
export 'portable_stub.dart' if (dart.library.io) 'portable_io.dart';
