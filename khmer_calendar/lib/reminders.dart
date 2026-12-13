import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'notify_stub.dart' if (dart.library.html) 'notify_web.dart' as webnotify;
import 'notify/kinds.dart';
import 'reminder_claim_stub.dart'
    if (dart.library.io) 'reminder_claim_io.dart';
import 'store.dart';
import 'windows_native.dart';

final _plugin = FlutterLocalNotificationsPlugin();
var _ready = false;
var _bound = false;
Timer? _syncDebounce;
Timer? _webTick;
Timer? _desktopTick;
final _fired = <String>{};
var _webShots = <ReminderShot>[];
var _desktopShots = <ReminderShot>[];
String _reminderSig = '';

NotificationDetails _detailsFor(String channel) {
  final android = switch (channel) {
    'public' => const AndroidNotificationDetails(
        'khmer_public',
        'Public holidays',
        channelDescription: 'Public holiday alerts',
        importance: Importance.high,
        priority: Priority.high,
        icon: 'ic_stat_notify',
      ),
    'religious' || 'others' => const AndroidNotificationDetails(
        'khmer_religious',
        'Other holidays',
        channelDescription: 'Alerts for other holidays',
        importance: Importance.high,
        priority: Priority.high,
        icon: 'ic_stat_notify',
        color: Color(0xFF1E88E5),
      ),
    'tasks' => const AndroidNotificationDetails(
        'khmer_tasks',
        'Tasks',
        channelDescription: 'Task reminders',
        importance: Importance.high,
        priority: Priority.high,
        icon: 'ic_stat_notify',
      ),
    'sil' => const AndroidNotificationDetails(
        'khmer_sil',
        'Sil days',
        channelDescription: 'Sil day alerts',
        importance: Importance.high,
        priority: Priority.high,
        icon: 'ic_stat_notify',
      ),
    'updates' => const AndroidNotificationDetails(
        'khmer_updates',
        'App updates',
        channelDescription: 'New version alerts',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        icon: 'ic_stat_notify',
      ),
    'daily' => const AndroidNotificationDetails(
        'khmer_daily',
        'Daily reminder',
        channelDescription: 'Morning calendar recap',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        icon: 'ic_stat_notify',
      ),
    _ => const AndroidNotificationDetails(
        'khmer_tasks',
        'Tasks',
        channelDescription: 'Task reminders',
        importance: Importance.high,
        priority: Priority.high,
        icon: 'ic_stat_notify',
      ),
  };
  // Windows needs its own details object; without it the plugin gets null and
  // never shows a toast (common cause of "Windows can't send notification").
  const windows = WindowsNotificationDetails(
    duration: WindowsNotificationDuration.long,
  );
  return NotificationDetails(
    android: android,
    iOS: const DarwinNotificationDetails(
        presentAlert: true, presentBadge: true, presentSound: true),
    macOS: const DarwinNotificationDetails(
        presentAlert: true, presentBadge: true, presentSound: true),
    linux: const LinuxNotificationDetails(),
    windows: windows,
  );
}

void bindReminderSync(AppStore store) {
  if (_bound) return;
  _bound = true;
  store.addListener(() {
    final sig = _reminderSignature(store);
    if (store.notifyOn) {
      if (sig == _reminderSig) return;
    } else if (_reminderSig.isEmpty) {
      return;
    }
    _syncDebounce?.cancel();
    _syncDebounce =
        Timer(const Duration(milliseconds: 400), () => syncReminders(store));
  });
}

Future<void> initReminderEngine() async {
  if (_ready) return;
  if (kIsWeb) {
    _ready = true;
    return;
  }
  try {
    tzdata.initializeTimeZones();
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      try {
        tz.setLocalLocation(tz.getLocation('Asia/Phnom_Penh'));
      } catch (_) {
        tz.setLocalLocation(tz.UTC);
      }
    }
    const android = AndroidInitializationSettings('ic_stat_notify');
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const linux = LinuxInitializationSettings(defaultActionName: 'Open');
    const windows = WindowsInitializationSettings(
      appName: 'Khmer Calendar',
      appUserModelId: 'MounSokdara.KhmerCalendar',
      // Stable GUID for the toast activator (must stay fixed across releases).
      guid: 'c4e8f1a2-9b7d-4c3e-8f16-2a91d05b6e44',
    );
    const settings = InitializationSettings(
      android: android,
      iOS: darwin,
      macOS: darwin,
      linux: linux,
      windows: windows,
    );
    await _plugin.initialize(settings);
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        'khmer_reminders',
        'Reminders',
        description: 'Task and holiday reminders',
        importance: Importance.high,
      ),
    );
    _ready = true;
  } catch (e) {
    debugPrint('reminders init: $e');
  }
}

/// Shows one notification right now (used for the new update alert).
Future<void> showNowNotification(String key, String title, String body, {String channel = 'updates'}) async {
  if (kIsWeb) {
    if (webnotify.isBrowserNotificationGranted()) webnotify.showBrowserNotification(title, body, tag: key);
    return;
  }
  await initReminderEngine();
  if (!_ready) return;
  try {
    await _plugin.show(key.hashCode & 0x7fffffff, title, body, _detailsFor(channel));
  } catch (e) {
    debugPrint('notice $key: $e');
  }
}

Future<bool> requestOsNotificationPermission() async {
  if (kIsWeb) return webnotify.requestBrowserNotification();
  await initReminderEngine();
  var ok = false;
  try {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final a = await android?.requestNotificationsPermission();
    if (a == true) ok = true;
    try {
      await android?.requestExactAlarmsPermission();
    } catch (_) {}
  } catch (e) {
    debugPrint('android notify request: $e');
  }
  try {
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
    final i =
        await ios?.requestPermissions(alert: true, badge: true, sound: true);
    if (i == true) ok = true;
  } catch (e) {
    debugPrint('ios notify request: $e');
  }
  try {
    final mac = _plugin.resolvePlatformSpecificImplementation<
        MacOSFlutterLocalNotificationsPlugin>();
    final m =
        await mac?.requestPermissions(alert: true, badge: true, sound: true);
    if (m == true) ok = true;
  } catch (e) {
    debugPrint('mac notify request: $e');
  }
  if (defaultTargetPlatform == TargetPlatform.linux ||
      defaultTargetPlatform == TargetPlatform.windows) {
    ok = ok || _ready;
  }
  return ok;
}

Future<void> cancelAllReminders() async {
  _reminderSig = '';
  _webTick?.cancel();
  _webTick = null;
  _webShots = [];
  _desktopTick?.cancel();
  _desktopTick = null;
  _desktopShots = [];
  _fired.clear();
  if (!_ready || kIsWeb) return;
  try {
    await _plugin.cancelAll();
  } catch (_) {}
}

List<ReminderShot> _collect(AppStore store) {
  final now = DateTime.now();
  final skipNative = androidNativeAlarms;
  final out = <ReminderShot>[];
  for (final kind in reminderKinds) {
    if (!kind.enabled(store)) continue;
    if (skipNative && kind.nativeAndroid) continue;
    out.addAll(kind.collect(store, now));
  }
  return out;
}

void _fireWebDue() {
  if (!webnotify.isBrowserNotificationGranted()) return;
  final now = DateTime.now();
  final todayStart = DateTime(now.year, now.month, now.day);
  for (final p in _webShots) {
    if (_fired.contains(p.key)) continue;
    if (p.when.isAfter(now.add(const Duration(seconds: 20)))) continue;
    if (p.when.isBefore(todayStart)) continue;
    _fired.add(p.key);
    webnotify.showBrowserNotification(p.title, p.resolveBody(), tag: p.key);
  }
}

void _armWeb(List<ReminderShot> shots) {
  _webShots = shots;
  _webTick?.cancel();
  _webTick = Timer.periodic(const Duration(seconds: 15), (_) => _fireWebDue());
  _fireWebDue();
}

/// Windows / Linux: the plugin cannot schedule future notifications there, so
/// while a process is alive (window or --autostart helper) it shows each
/// reminder itself when due.
Future<void> _showDesktop(ReminderShot p) async {
  final body = p.resolveBody();
  // Prefer native plugin first (more reliable when AUMID is registered).
  var shown = false;
  try {
    await _plugin.show(
      p.key.hashCode & 0x7fffffff,
      p.title,
      body,
      _detailsFor(p.channel),
    );
    shown = true;
  } catch (e) {
    debugPrint('desktop plugin show ${p.key}: $e');
  }
  // Also try PowerShell toast as a second path for unpackaged Windows builds.
  if (defaultTargetPlatform == TargetPlatform.windows) {
    try {
      await showWindowsToast(p.title, body);
    } catch (e) {
      debugPrint('desktop ps toast ${p.key}: $e');
    }
  }
  if (!shown) {
    debugPrint('desktop show failed ${p.key}');
  }
}

void _fireDesktopDue() {
  if (!_ready || kIsWeb) return;
  final now = DateTime.now();
  for (final p in _desktopShots) {
    if (_fired.contains(p.key)) continue;
    if (p.when.isAfter(now.add(const Duration(seconds: 15)))) continue;
    // Too old (app was closed): drop instead of spamming a burst of toasts.
    // daily / sil / holidays: same calendar day is still OK.
    // tasks: up to 2 hours late (matches collect catch-up).
    final sameDay = p.when.year == now.year &&
        p.when.month == now.month &&
        p.when.day == now.day;
    final bool tooOld;
    if (p.channel == 'daily' || p.channel == 'sil' || p.channel == 'public' || p.channel == 'others' || p.channel == 'religious') {
      tooOld = !sameDay;
    } else {
      tooOld = p.when.isBefore(now.subtract(const Duration(hours: 2)));
    }
    if (tooOld) continue;
    _fired.add(p.key);
    // Window and background helper may both be running: only one shows it.
    if (!claimReminder(p.key)) continue;
    unawaited(_showDesktop(p));
  }
}

void _armDesktop(List<ReminderShot> shots) {
  _desktopShots = shots;
  _desktopTick?.cancel();
  _desktopTick =
      Timer.periodic(const Duration(seconds: 20), (_) => _fireDesktopDue());
  _fireDesktopDue();
}

Future<void> _scheduleNative(ReminderShot shot, int id, bool exact) async {
  if (shot.when.isBefore(DateTime.now())) return;
  final when = tz.TZDateTime.from(shot.when, tz.local);
  final body = shot.resolveBody();
  final details = _detailsFor(shot.channel);

  Future<void> run(AndroidScheduleMode mode) {
    return _plugin.zonedSchedule(
      id,
      shot.title,
      body,
      when,
      details,
      androidScheduleMode: mode,
    );
  }

  try {
    await run(exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle);
  } catch (err) {
    debugPrint('schedule $id: $err');
    if (exact) {
      try {
        await run(AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (err2) {
        debugPrint('schedule fallback $id: $err2');
      }
    }
  }
}

// Changes at midnight so reminders that only queue the next occurrence
// (the daily 7:00 one) are collected again every day.
String _dayKey() {
  final n = DateTime.now();
  return '${n.year}-${n.month}-${n.day}';
}

String _reminderSignature(AppStore store) =>
    '${_dayKey()}|${store.notifyOn}|${store.notifyDaily}|${store.notifySil}|${store.notifyPublic}|${store.notifyOthers}|${store.notifyTasks}|${store.notifyTomorrow}|${store.tomorrowTasks}|${store.tomorrowHolidays}|${store.tomorrowLunar}|${store.backgroundOn}|${store.lang}|${store.events.map((e) => '${e.id}:${e.date}:${e.endDate}:${e.startTime}:${e.reminderDate}:${e.reminderTime}:${e.done}').join(',')}';

List<ReminderShot> _pluginPending(List<ReminderShot> shots) {
  final now = DateTime.now();
  final future = shots.where((s) => s.when.isAfter(now)).toList()
    ..sort((a, b) => a.when.compareTo(b.when));
  if (defaultTargetPlatform != TargetPlatform.iOS) return future;
  const iosPendingCap = 60;
  if (future.length <= iosPendingCap) return future;
  return future.sublist(0, iosPendingCap);
}

bool get _isDesktop =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux);

Future<void> syncReminders(AppStore store) async {
  if (!_ready) {
    if (store.notifyOn) await initReminderEngine();
    if (!_ready) return;
  }
  if (!store.notifyOn) {
    _reminderSig = '';
    await cancelAllReminders();
    return;
  }
  final sig = _reminderSignature(store);
  if (sig == _reminderSig) return;
  _reminderSig = sig;
  if (!androidNativeAlarms) await ensureNotifyLists();
  final shots = _collect(store);
  debugPrint(
      'syncReminders: ${shots.length} shots '
      '(daily=${shots.where((s) => s.channel == 'daily').length} '
      'sil=${shots.where((s) => s.channel == 'sil').length} '
      'tasks=${shots.where((s) => s.channel == 'tasks').length} '
      'public=${shots.where((s) => s.channel == 'public').length} '
      'others=${shots.where((s) => s.channel == 'others' || s.channel == 'religious').length})');
  if (kIsWeb) {
    _armWeb(shots);
    return;
  }
  try {
    await _plugin.cancelAll();
  } catch (_) {}
  if (!_isDesktop) {
    var id = 1;
    for (final shot in _pluginPending(shots)) {
      await _scheduleNative(shot, id++, store.backgroundOn);
    }
  }
  // Keep a local timer on desktop so reminders still fire while the process
  // is alive (windowed or --autostart), which is more reliable on unpackaged
  // Windows builds.
  if (_isDesktop) {
    _armDesktop(shots);
  }
}
