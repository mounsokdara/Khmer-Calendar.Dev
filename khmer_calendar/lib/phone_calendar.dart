import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';

import 'calendar/chhankitek.dart';
import 'calendar/observances.dart';
import 'dates.dart';
import 'i18n.dart';
import 'store.dart';

const _channel = MethodChannel('khmer.permissions');
const _epochJulianDay = 2440588;

bool get phoneCalendarSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

class PhoneCalendarInfo {
  const PhoneCalendarInfo(this.id, this.name, this.account, this.color, {this.writable = false, this.local = false});

  final String id;
  final String name;
  final String account;
  final Color color;
  final bool writable;
  final bool local;
}

Future<bool> calendarAllowed() async {
  if (!phoneCalendarSupported) return false;
  try {
    return (await Permission.calendarFullAccess.status).isGranted;
  } catch (_) {
    return false;
  }
}

Future<bool> requestCalendar() async {
  if (!phoneCalendarSupported) return false;
  try {
    return (await Permission.calendarFullAccess.request()).isGranted;
  } catch (_) {
    return false;
  }
}

Future<List<PhoneCalendarInfo>> phoneCalendars() async {
  if (!phoneCalendarSupported) return const [];
  try {
    final raw = await _channel.invokeMethod<List<dynamic>>('phoneCalendars') ?? const [];
    return [
      for (final row in raw)
        if (row is Map)
          PhoneCalendarInfo(
            '${row['id']}',
            '${row['name']}',
            '${row['account']}',
            Color(0xFF000000 | ((row['color'] as int? ?? 0) & 0xFFFFFF)),
            writable: row['writable'] == true,
            local: row['local'] == true,
          ),
    ];
  } catch (e) {
    debugPrint('phone calendars failed: $e');
    return const [];
  }
}

CalendarEvent phoneEventFrom(Map<dynamic, dynamic> row, String untitled) {
  String dayIso(int julian) => isoOf(DateTime(1970, 1, 1 + julian - _epochJulianDay));
  String clock(int minutes) {
    final m = minutes.clamp(0, 24 * 60 - 1);
    return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  }

  final allDay = row['allDay'] == true;
  final startDay = row['startDay'] as int;
  final endDay = row['endDay'] as int;
  final title = (row['title'] as String? ?? '').trim();
  return CalendarEvent(
    id: '$phoneEventPrefix${row['id']}-${row['begin']}-${row['end']}',
    title: title.isEmpty ? untitled : title,
    date: dayIso(startDay),
    endDate: endDay > startDay ? dayIso(endDay) : null,
    allDay: allDay,
    startTime: allDay ? null : clock(row['startMinute'] as int),
    endTime: allDay ? null : clock(row['endMinute'] as int),
  );
}

var _loadRound = 0;

Future<void> refreshPhoneEvents(AppStore store) async {
  if (!phoneCalendarSupported) return;
  final round = ++_loadRound;
  if (!store.phoneCalOn || !await calendarAllowed()) {
    if (round == _loadRound) store.setPhoneEvents(const []);
    return;
  }
  final now = DateTime.now();
  try {
    final raw = await _channel.invokeMethod<List<dynamic>>('phoneEvents', {
          'from': DateTime(now.year - 1, now.month, now.day).millisecondsSinceEpoch,
          'today': DateTime(now.year, now.month, now.day).millisecondsSinceEpoch,
          'to': DateTime(now.year + 2, now.month, now.day).millisecondsSinceEpoch,
          'hidden': List<String>.from(store.phoneHidden),
        }) ??
        const [];
    if (round != _loadRound || !store.phoneCalOn) return;
    final untitled = t(store.lang, 'phoneUntitled');
    store.setPhoneEvents([
      for (final row in raw)
        if (row is Map) phoneEventFrom(row, untitled),
    ]);
  } catch (e) {
    debugPrint('phone events failed: $e');
  }
}

var _bound = false;

void bindPhoneCalendar(AppStore store) {
  if (_bound || !phoneCalendarSupported) return;
  _bound = true;
  AppLifecycleListener(onResume: () => refreshPhoneEvents(store));
  refreshPhoneEvents(store);
}

Future<void> openPhoneEvent(String id) async {
  final parts = id.substring(phoneEventPrefix.length).split('-');
  if (parts.length < 3) return;
  try {
    await _channel.invokeMethod<bool>('phoneOpen', {
      'id': int.parse(parts[0]),
      'begin': int.parse(parts[1]),
      'end': int.parse(parts[2]),
    });
  } catch (e) {
    debugPrint('open phone event failed: $e');
  }
}

DateTime _at(DateTime day, String? clock) {
  final parts = (clock ?? '').split(':').map(int.tryParse).toList();
  return DateTime(day.year, day.month, day.day, parts.first ?? 0, parts.length > 1 ? parts[1] ?? 0 : 0);
}

Future<bool> sendToPhoneCalendar(CalendarEvent e) async {
  final first = fromIso(e.date);
  var last = fromIso(e.endDate ?? e.date);
  if (last.isBefore(first)) last = first;
  final allDay = e.allDay ?? true;
  final begin = allDay ? first : _at(first, e.startTime);
  var end = allDay ? DateTime(last.year, last.month, last.day, 12) : _at(last, e.endTime ?? e.startTime);
  if (!end.isAfter(begin)) end = begin.add(const Duration(hours: 1));
  const rules = {'daily': 'FREQ=DAILY', 'weekly': 'FREQ=WEEKLY', 'monthly': 'FREQ=MONTHLY', 'yearly': 'FREQ=YEARLY'};
  try {
    return await _channel.invokeMethod<bool>('phoneInsert', {
          'title': e.title,
          'notes': e.notes ?? '',
          'begin': begin.millisecondsSinceEpoch,
          'end': end.millisecondsSinceEpoch,
          'allDay': allDay,
          'rule': rules[e.repeat] ?? '',
        }) ??
        false;
  } catch (e) {
    debugPrint('send to phone failed: $e');
    return false;
  }
}

Map<String, Object> phoneEventData(CalendarEvent e, String calendarId) {
  final first = fromIso(e.date);
  var last = fromIso(e.endDate ?? e.date);
  if (last.isBefore(first)) last = first;
  final allDay = e.allDay ?? false;
  final begin = allDay ? DateTime.utc(first.year, first.month, first.day) : _at(first, e.startTime);
  var end = allDay ? DateTime.utc(last.year, last.month, last.day + 1) : _at(last, e.endTime ?? e.startTime);
  if (end.isBefore(begin)) end = begin.add(const Duration(hours: 1));
  const rules = {'daily': 'FREQ=DAILY', 'weekly': 'FREQ=WEEKLY', 'monthly': 'FREQ=MONTHLY', 'yearly': 'FREQ=YEARLY'};
  return {
    'calendar': calendarId,
    'title': e.title,
    'notes': e.notes ?? '',
    'location': e.location,
    'begin': begin.millisecondsSinceEpoch,
    'end': end.millisecondsSinceEpoch,
    'allDay': allDay,
    'rule': rules[e.repeat] ?? '',
    'status': e.status,
    'color': e.color,
    'reminders': [for (final m in e.reminders) allDay ? (m < 480 ? 0 : m - 480) : m],
  };
}

Future<bool> saveToPhoneCalendar(CalendarEvent e, String calendarId) async {
  if (!phoneCalendarSupported) return false;
  try {
    return await _channel.invokeMethod<bool>('phoneSave', phoneEventData(e, calendarId)) ?? false;
  } catch (error) {
    debugPrint('save to phone failed: $error');
    return false;
  }
}

List<Map<String, Object>> phoneHolidayItems(Lang lang, int year) {
  final items = <Map<String, Object>>[];
  final seen = <String>{};
  void add(DateTime day, String title) {
    final number = DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    if (seen.add('$number|$title')) items.add({'day': number, 'title': title});
  }

  for (final y in [year, year + 1]) {
    for (final o in holidayObservancesOfYear(y)) {
      add(fromIso(o.date), obsTitle(o, lang));
    }
    for (var day = DateTime(y, 1, 1); day.year == y; day = addDays(day, 1)) {
      if (lunarOf(day).isSilDay) add(day, t(lang, 'silDay'));
    }
  }
  return items;
}

Future<int> addHolidaysToPhone(Lang lang) async {
  try {
    return await _channel.invokeMethod<int>('phoneAddHolidays', {
          'name': t(lang, 'appName'),
          'items': phoneHolidayItems(lang, DateTime.now().year),
        }) ??
        0;
  } catch (e) {
    debugPrint('add holidays failed: $e');
    return 0;
  }
}

Future<bool> removePhoneHolidays() async {
  try {
    return await _channel.invokeMethod<bool>('phoneRemoveHolidays') ?? false;
  } catch (e) {
    debugPrint('remove holidays failed: $e');
    return false;
  }
}

Future<int> phoneHolidayCount() async {
  if (!await calendarAllowed()) return 0;
  try {
    return await _channel.invokeMethod<int>('phoneHolidayCount') ?? 0;
  } catch (_) {
    return 0;
  }
}
