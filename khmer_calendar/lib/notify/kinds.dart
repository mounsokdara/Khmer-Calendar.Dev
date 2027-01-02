import 'package:flutter/foundation.dart';

import '../calendar/chhankitek.dart';
import '../calendar/date_limits.dart';
import '../calendar/observances.dart';
import '../dates.dart';
import '../i18n.dart';
import '../store.dart';

class ReminderShot {
  const ReminderShot(this.key, this.title, this.body, this.when, {this.channel = 'tasks', this.bodyOf});
  final String key;
  final String title;
  final String body;
  final DateTime when;
  final String channel;
  final String Function()? bodyOf;

  String resolveBody() => bodyOf == null ? body : bodyOf!();
}

abstract class ReminderKind {
  const ReminderKind();
  bool enabled(AppStore store);
  bool get nativeAndroid => false;
  List<ReminderShot> collect(AppStore store, DateTime now);
}

const reminderKinds = <ReminderKind>[
  DailyReminder(),
  SilReminder(),
  PublicHolidayReminder(),
  OtherHolidayReminder(),
  TaskReminder(),
  TomorrowReminder(),
];

bool get _desktopCatchUp =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux);

String silPhaseLabel(LunarDay info, Lang lang) {
  if (lang == Lang.en) {
    final wax = info.moonStatus == 'កើត' ? 'waxing' : 'waning';
    return '${info.moonDay} $wax';
  }
  return '${info.moonDayKhmer}${info.moonStatus}';
}

String calendarDetail(DateTime day, Lang lang) {
  final info = lunarOf(day);
  final lunar = lang == Lang.en ? lunarLabel(isoOf(day), lang) : info.lunarDateText;
  final greg = lang == Lang.en ? gregorianLabel(day, lang) : info.gregorianDateText;
  return '$lunar\n$greg';
}

class DayDigest {
  const DayDigest(this.title, this.body);
  final String title;
  final String body;
}

String _khmerDigits(String s) => s.replaceAllMapped(RegExp(r'[0-9]'), (m) => '០១២៣៤៥៦៧៨៩'[int.parse(m[0]!)]);

String _digestTime(String hhmm, Lang lang) {
  if (lang == Lang.en) return formatTime12(hhmm);
  final hour = int.tryParse(hhmm.split(':').first) ?? 0;
  final part = hour < 4 || hour >= 21
      ? 'យប់'
      : hour < 12
          ? 'ព្រឹក'
          : hour == 12
              ? 'ថ្ងៃត្រង់'
              : hour < 18
                  ? 'រសៀល'
                  : 'ល្ងាច';
  return '${_khmerDigits(formatTime12(hhmm).split(' ').first)} $part';
}

String _digestDate(DateTime day, Lang lang) {
  final month = monthsOf(lang)[day.month - 1];
  if (lang == Lang.en) return '${day.day} ${month.substring(0, 3)}, ${day.year}';
  return _khmerDigits('${day.day} $month ${day.year}');
}

String _lunarShort(DateTime day, Lang lang) {
  final info = lunarOf(day);
  if (lang != Lang.en) return '${info.moonDayKhmer}${info.moonStatus}';
  final full = lunarLabel(isoOf(day), lang).split(' · ').first;
  final short = full.substring(full.indexOf(' ') + 1);
  if (short.startsWith('15 waxing ')) return short.replaceFirst(' waxing', '');
  return short.replaceFirst('waxing', 'Kert').replaceFirst('waning', 'Roach');
}

DayDigest _digestOf(
  Lang lang,
  DateTime day, {
  required bool tomorrow,
  List<String> names = const [],
  String clock = '',
  bool sil = false,
  bool lunar = true,
  String extra = '',
}) {
  final which = tomorrow ? 'Tomorrow' : 'Today';
  final lines = <String>[];
  if (names.isNotEmpty) {
    final and = t(lang, 'digestAnd');
    final list = names.length <= 2
        ? names.join(and)
        : '${names.take(2).join(', ')}$and${lang == Lang.en ? '${names.length - 2} ' : _khmerDigits('${names.length - 2}')}${t(lang, 'digestMore')}';
    final at = names.length == 1 && clock.isNotEmpty ? ' ${t(lang, 'digestAt')} ${_digestTime(clock, lang)}' : '';
    lines.add('${t(lang, 'digest$which${names.length == 1 ? '1' : 'N'}')}$list$at');
  }
  if (sil) lines.add(t(lang, 'digestSil${names.isNotEmpty ? 'Also' : ''}$which'));
  final date = _digestDate(day, lang);
  final sep = lang == Lang.en ? ', ' : ' ';
  final weekday = weekdaysFull(lang)[day.weekday % 7];
  final dayName = lang == Lang.en ? weekday : 'ថ្ងៃ$weekday';
  lines.add('$dayName ${lunar ? '$date$sep${_lunarShort(day, lang)}' : date}');
  if (extra.isNotEmpty) lines.add(extra);
  return DayDigest(lines.first, lines.skip(1).join('\n'));
}

DayDigest? dayDigest(
  AppStore store,
  DateTime day, {
  required bool tomorrow,
  bool holidays = true,
  bool tasks = true,
  bool lunar = true,
}) {
  final lang = store.lang;
  final iso = isoOf(day);
  final names = <String>[];
  var soleClock = '';
  if (holidays) {
    for (final h in holidayObservancesOn(iso)) {
      names.add(_holidayName(obsTitle(h, lang), h.holidayType ?? HolidayType.traditional, lang));
    }
  }
  if (tasks) {
    for (final e in store.reminderEvents) {
      if (e.done == true || e.isCancelled || !eventOccursOn(e, day)) continue;
      names.add('${e.title} (${t(lang, isPhoneEventId(e.id) ? 'digestPhone' : e.isEvent ? 'eventKind' : 'task')})');
      soleClock = e.allDay == true ? '' : (e.startTime ?? '');
    }
  }
  final sil = store.notifySil && lunarOf(day).isSilDay;
  if (names.isEmpty && !sil) return null;
  return _digestOf(lang, day, tomorrow: tomorrow, names: names, clock: soleClock, sil: sil, lunar: lunar);
}

String _holidayName(String name, HolidayType type, Lang lang) {
  final tag = type == HolidayType.public ? t(lang, 'digestHoliday') : holidayTypeLabel(type, lang);
  return '$name ($tag)';
}

class DailyReminder extends ReminderKind {
  const DailyReminder();

  @override
  bool enabled(AppStore store) => store.notifyDaily;

  @override
  bool get nativeAndroid => true;

  @override
  List<ReminderShot> collect(AppStore store, DateTime now) {
    final out = <ReminderShot>[];
    final first = DateTime(now.year, now.month, now.day);
    for (var i = 0; i <= 45; i++) {
      final day = addDays(first, i);
      final when = DateTime(day.year, day.month, day.day, 7);
      if (!when.isAfter(now) && !(_desktopCatchUp && i == 0)) continue;
      final d = dayDigest(store, when, tomorrow: false);
      if (d == null) continue;
      out.add(ReminderShot('daily-${isoOf(when)}', d.title, d.body, when, channel: 'daily'));
    }
    return out;
  }
}

class SilReminder extends ReminderKind {
  const SilReminder();

  @override
  bool enabled(AppStore store) => store.notifySil;

  @override
  bool get nativeAndroid => true;

  @override
  List<ReminderShot> collect(AppStore store, DateTime now) {
    final lang = store.lang;
    final out = <ReminderShot>[];
    for (final iso in upcomingSilDates()) {
      final d = fromIso(iso);
      final when = DateTime(d.year, d.month, d.day, 7);
      final sameDay = when.year == now.year &&
          when.month == now.month &&
          when.day == now.day;
      if (!when.isAfter(now) && !(_desktopCatchUp && sameDay)) continue;
      out.add(
        ReminderShot(
          'sil-$iso',
          _digestOf(lang, d, tomorrow: false, sil: true).title,
          '',
          when,
          channel: 'sil',
          bodyOf: () => _digestOf(lang, d, tomorrow: false, sil: true).body,
        ),
      );
    }
    return out;
  }
}

List<ReminderShot> _holidayShotsFrom(
  AppStore store,
  DateTime now,
  List<Map<String, String>> items,
  String channel,
) {
  final lang = store.lang;
  final byDay = <String, List<Map<String, String>>>{};
  for (final h in items) {
    byDay.putIfAbsent(h['d']!, () => []).add(h);
  }
  final out = <ReminderShot>[];
  for (final entry in byDay.entries) {
    final day = fromIso(entry.key);
    final when = DateTime(day.year, day.month, day.day, 8);
    final sameDay = when.year == now.year &&
        when.month == now.month &&
        when.day == now.day;
    if (!when.isAfter(now) && !(_desktopCatchUp && sameDay)) continue;
    DayDigest digest() {
      final seen = <String>{};
      final names = <String>[];
      for (final h in entry.value) {
        final type = switch (h['type']) {
          'public' => HolidayType.public,
          'international' => HolidayType.international,
          'traditional' => HolidayType.traditional,
          _ => HolidayType.religious,
        };
        final name = _holidayName(lang == Lang.en ? h['en']! : h['km']!, type, lang);
        if (seen.add(name)) names.add(name);
      }
      return _digestOf(lang, day, tomorrow: false, names: names);
    }

    out.add(
      ReminderShot(
        'hol-$channel-${entry.key}',
        digest().title,
        '',
        when,
        channel: channel,
        bodyOf: () => digest().body,
      ),
    );
  }
  return out;
}

class PublicHolidayReminder extends ReminderKind {
  const PublicHolidayReminder();

  @override
  bool enabled(AppStore store) => store.notifyPublic;

  @override
  bool get nativeAndroid => true;

  @override
  List<ReminderShot> collect(AppStore store, DateTime now) =>
      _holidayShotsFrom(store, now, upcomingHolidays(HolidayType.public), 'public');
}

class OtherHolidayReminder extends ReminderKind {
  const OtherHolidayReminder();

  @override
  bool enabled(AppStore store) => store.notifyOthers;

  @override
  bool get nativeAndroid => true;

  @override
  List<ReminderShot> collect(AppStore store, DateTime now) =>
      _holidayShotsFrom(store, now, upcomingOtherHolidays(), 'others');
}

class TaskReminder extends ReminderKind {
  const TaskReminder();

  @override
  bool enabled(AppStore store) => store.notifyTasks;

  @override
  bool get nativeAndroid => true;

  @override
  List<ReminderShot> collect(AppStore store, DateTime now) {
    final lang = store.lang;
    final out = <ReminderShot>[];
    for (final e in store.events) {
      if (e.done == true) continue;
      if (e.isEvent) {
        out.addAll(_eventShots(lang, e, now));
        continue;
      }
      if (e.repeat.isNotEmpty) {
        out.addAll(_repeatShots(store, lang, e, now));
        continue;
      }
      final reminder = (e.reminderDate ?? '').trim();
      if (reminder.isNotEmpty) {
        final shot = _taskShot(store, lang, e, fromIso(reminder), e.reminderTime, now,
            eventDay: e.date.isEmpty ? null : fromIso(e.date));
        if (shot != null) out.add(shot);
        continue;
      }
      if (e.date.isEmpty) continue;
      final start = fromIso(e.date);
      var end = fromIso(e.endDate ?? e.date);
      if (end.isBefore(start)) end = start;
      for (var d = start; !d.isAfter(end); d = addDays(d, 1)) {
        final shot = _taskShot(store, lang, e, d, e.allDay == true ? null : e.startTime, now);
        if (shot != null) out.add(shot);
      }
    }
    return out;
  }
}

const _repeatDays = 45;
const _repeatSearchDays = 800;

List<ReminderShot> _repeatShots(AppStore store, Lang lang, CalendarEvent e, DateTime now) {
  final first = parseIsoStrict(e.date);
  if (first == null) return const [];
  final reminder = parseIsoStrict((e.reminderDate ?? '').trim());
  final lead = reminder == null ? 0 : dayIndexOf(first) - dayIndexOf(reminder);
  final clock = reminder != null ? e.reminderTime : (e.allDay == true ? null : e.startTime);
  final today = DateTime(now.year, now.month, now.day);
  final out = <ReminderShot>[];
  for (var i = 0; i <= _repeatSearchDays; i++) {
    if (i > _repeatDays && out.isNotEmpty) break;
    final day = addDays(today, i);
    final target = addDays(day, lead);
    final hit = reminder == null ? eventOccursOn(e, day) : eventStartsOn(e, target);
    if (!hit) continue;
    final shot = _taskShot(store, lang, e, day, clock, now, eventDay: reminder == null ? null : target);
    if (shot != null) out.add(shot);
  }
  return out;
}

List<ReminderShot> _eventShots(Lang lang, CalendarEvent e, DateTime now) {
  final first = parseIsoStrict(e.date);
  if (first == null || e.isCancelled || e.reminders.isEmpty) return const [];
  if (e.repeat.isEmpty) return _eventShotsOn(lang, e, first, now);
  final today = DateTime(now.year, now.month, now.day);
  final lead = e.reminders.fold(0, (a, b) => b > a ? b : a) ~/ (24 * 60) + 1;
  final out = <ReminderShot>[];
  for (var i = 0; i <= _repeatSearchDays; i++) {
    if (i > _repeatDays + lead && out.isNotEmpty) break;
    final day = addDays(today, i);
    if (eventStartsOn(e, day)) out.addAll(_eventShotsOn(lang, e, day, now));
  }
  return out;
}

List<ReminderShot> _eventShotsOn(Lang lang, CalendarEvent e, DateTime day, DateTime now) {
  final clock = e.allDay == true ? '' : (e.startTime ?? '');
  var hour = 8;
  var minute = 0;
  if (clock.contains(':')) {
    final p = clock.split(':');
    hour = int.tryParse(p[0]) ?? 8;
    minute = int.tryParse(p[1]) ?? 0;
  }
  final extra = [e.location.trim(), (e.notes ?? '').trim()].where((s) => s.isNotEmpty).join('\n');
  final out = <ReminderShot>[];
  for (final before in e.reminders) {
    final when = DateTime(day.year, day.month, day.day, hour, minute - before);
    if (!when.isAfter(now)) {
      if (!_desktopCatchUp || now.difference(when) > const Duration(hours: 2)) continue;
    }
    final notifyDay = DateTime(when.year, when.month, when.day);
    final gap = dayIndexOf(day) - dayIndexOf(notifyDay);
    final name = '${e.title} (${t(lang, 'eventKind')})';
    DayDigest digest() {
      if (gap > 1) {
        final at = clock.isEmpty ? '' : ' ${t(lang, 'digestAt')} ${_digestTime(clock, lang)}';
        final info = _digestOf(lang, day, tomorrow: false, extra: extra);
        return DayDigest('${t(lang, 'digestSoon')}$name$at', [info.title, if (info.body.isNotEmpty) info.body].join('\n'));
      }
      return _digestOf(lang, day, tomorrow: gap == 1, names: [name], clock: clock, extra: extra);
    }

    out.add(
      ReminderShot(
        'event-${e.id}-${isoOf(day)}-$before',
        digest().title,
        '',
        when,
        channel: 'tasks',
        bodyOf: () => digest().body,
      ),
    );
  }
  return out;
}

class TomorrowReminder extends ReminderKind {
  const TomorrowReminder();

  static const _hour = 20;
  static const _days = 45;

  @override
  bool enabled(AppStore store) => store.notifyTomorrow;

  @override
  bool get nativeAndroid => true;

  @override
  List<ReminderShot> collect(AppStore store, DateTime now) {
    final out = <ReminderShot>[];
    final first = DateTime(now.year, now.month, now.day);
    DayDigest? digestOf(DateTime target) => dayDigest(
          store,
          target,
          tomorrow: true,
          holidays: store.tomorrowHolidays,
          tasks: store.tomorrowTasks,
          lunar: store.tomorrowLunar,
        );
    for (var i = 0; i <= _days; i++) {
      final target = addDays(first, i + 1);
      final when = DateTime(target.year, target.month, target.day - 1, _hour);
      if (!when.isAfter(now)) continue;
      final d = digestOf(target);
      if (d == null) continue;
      out.add(
        ReminderShot(
          'tomorrow-${isoOf(target)}',
          d.title,
          d.body,
          when,
          channel: 'tomorrow',
          bodyOf: () => digestOf(target)?.body ?? d.body,
        ),
      );
    }
    return out;
  }
}

ReminderShot? _taskShot(
  AppStore store,
  Lang lang,
  CalendarEvent e,
  DateTime day,
  String? clock,
  DateTime now, {
  DateTime? eventDay,
}) {
  var hour = 8;
  var minute = 0;
  final tm = clock ?? '';
  if (tm.contains(':')) {
    final p = tm.split(':');
    hour = int.tryParse(p[0]) ?? 8;
    minute = int.tryParse(p.length > 1 ? p[1] : '0') ?? 0;
  }
  final when = DateTime(day.year, day.month, day.day, hour, minute);
  if (!when.isAfter(now)) {
    if (!_desktopCatchUp) return null;
    if (now.difference(when) > const Duration(hours: 2)) return null;
  }
  final time = '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  final notes = (e.notes ?? '').trim();
  final target = eventDay ?? day;
  final gap = DateTime(target.year, target.month, target.day).difference(DateTime(day.year, day.month, day.day)).inDays;
  final tomorrow = gap == 1;
  DayDigest digest() {
    final far = gap != 0 && !tomorrow ? ' ${t(lang, 'digestOn')}${_digestDate(target, lang)}' : '';
    return _digestOf(
      lang,
      tomorrow ? target : day,
      tomorrow: tomorrow,
      names: ['${e.title} (${t(lang, 'task')})$far'],
      clock: e.allDay == true ? '' : (e.startTime ?? ''),
      extra: notes,
    );
  }

  return ReminderShot(
    'task-${e.id}-${isoOf(day)}-$time',
    digest().title,
    '',
    when,
    channel: 'tasks',
    bodyOf: () => digest().body,
  );
}

bool get androidNativeAlarms => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

int notifyEndYear([DateTime? now]) {
  final n = now ?? DateTime.now();
  return n.year + 1;
}

String _horizonKey() => '${isoOf(DateTime.now())}|${notifyEndYear()}';

String? _silKey;
List<String>? _silCache;
String? _otherKey;
List<Map<String, String>>? _otherCache;
final _typeCache = <String, List<Map<String, String>>>{};

String _silKeyOf(DateTime now, int endYear) => '${isoOf(DateTime(now.year, now.month, now.day))}|$endYear';

Map<String, Object> _notifyListsIsolate(int _) => {
      'sil': upcomingSilDates(),
      'pub': upcomingHolidays(HolidayType.public),
      'others': upcomingOtherHolidays(),
    };

void seedNotifyListsFrom(Map<dynamic, dynamic> raw) {
  final now = DateTime.now();
  final sil = raw['sil'];
  if (sil is List) {
    _silKey = _silKeyOf(now, notifyEndYear(now));
    _silCache = sil.cast<String>().toList();
  }
  List<Map<String, String>> holidays(Object? v) =>
      (v as List).map((e) => Map<String, String>.from(e as Map)).toList();
  final pub = raw['pub'];
  if (pub is List) _typeCache['${_horizonKey()}|${HolidayType.public.name}'] = holidays(pub);
  final others = raw['others'];
  if (others is List) {
    _otherKey = _horizonKey();
    _otherCache = holidays(others);
  }
}

bool _notifyListsWarm() {
  final now = DateTime.now();
  return _silCache != null &&
      _silKey == _silKeyOf(now, notifyEndYear(now)) &&
      _otherCache != null &&
      _otherKey == _horizonKey() &&
      _typeCache.containsKey('${_horizonKey()}|${HolidayType.public.name}');
}

Future<void>? _notifyListsFuture;

Future<void> _loadNotifyLists() async {
  try {
    final raw = await compute<int, Map<String, Object>>(_notifyListsIsolate, 0);
    seedNotifyListsFrom(raw);
  } catch (_) {}
}

Future<void> ensureNotifyLists() {
  if (_notifyListsWarm()) return Future<void>.value();
  return _notifyListsFuture ??= _loadNotifyLists().whenComplete(() => _notifyListsFuture = null);
}

void warmNotifyLists() {
  if (androidNativeAlarms) return;
  Future<void>.delayed(const Duration(milliseconds: 300), () {
    ensureNotifyLists();
  });
}

List<String> upcomingSilDates({int? throughYear}) {
  final now = DateTime.now();
  final endYear = throughYear ?? notifyEndYear(now);
  final key = _silKeyOf(now, endYear);
  if (_silCache != null && _silKey == key) return _silCache!;
  final last = DateTime(endYear, 12, 31);
  final out = <String>[];
  var d = DateTime(now.year, now.month, now.day);
  while (!d.isAfter(last)) {
    if (lunarOf(d).isSilDay) out.add(isoOf(d));
    d = addDays(d, 1);
  }
  _silKey = key;
  _silCache = out;
  return out;
}

List<Map<String, String>> upcomingHolidays(HolidayType type) {
  final key = '${_horizonKey()}|${type.name}';
  final hit = _typeCache[key];
  if (hit != null) return hit;
  final out = _upcomingHolidayMaps((t) => t == type);
  _typeCache[key] = out;
  return out;
}

List<Map<String, String>> upcomingOtherHolidays() {
  final key = _horizonKey();
  if (_otherCache != null && _otherKey == key) return _otherCache!;
  final out = _upcomingHolidayMaps((type) => type != HolidayType.public);
  out.sort((a, b) => a['d']!.compareTo(b['d']!));
  _otherKey = key;
  _otherCache = out;
  return out;
}

List<Map<String, String>> _upcomingHolidayMaps(bool Function(HolidayType type) keep) {
  final now = DateTime.now();
  final today = isoOf(DateTime(now.year, now.month, now.day));
  final out = <Map<String, String>>[];
  final seen = <String>{};
  for (var y = now.year; y <= notifyEndYear(now); y++) {
    List<Observance> list;
    try {
      list = holidayObservancesOfYear(y);
    } catch (_) {
      continue;
    }
    for (final h in list) {
      final type = h.holidayType;
      if (type == null || !keep(type)) continue;
      if (h.date.compareTo(today) < 0) continue;
      final key = '${h.date}-${h.title}';
      if (!seen.add(key)) continue;
      out.add({'d': h.date, 'km': h.title, 'en': h.titleEn, 'type': type.name});
    }
  }
  return out;
}

List<Map<String, dynamic>> notifyItemsOf(AppStore store) {
  if (!store.notifyOn) return [];
  final now = DateTime.now();
  final out = <Map<String, dynamic>>[];
  for (final kind in reminderKinds) {
    if (!kind.enabled(store)) continue;
    for (final shot in kind.collect(store, now)) {
      final row = <String, dynamic>{
        'd': isoOf(DateTime(shot.when.year, shot.when.month, shot.when.day)),
        'h': shot.when.hour,
        'm': shot.when.minute,
        'ch': shot.channel,
        'title': shot.title,
      };
      final text = shot.resolveBody();
      if (text.isNotEmpty) row['notes'] = text;
      out.add(row);
    }
  }
  return out;
}

