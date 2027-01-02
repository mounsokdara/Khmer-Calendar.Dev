import '../dates.dart';
import '../i18n.dart';
import '../store.dart';
import 'chhankitek.dart';
import 'date_limits.dart';
import 'recurrence.dart';

enum Kind { holiday, sil, event }

class Observance {
  const Observance({
    required this.id,
    required this.date,
    required this.title,
    required this.titleEn,
    this.subtitle,
    this.subtitleEn,
    required this.kind,
    this.holidayType,
    this.eventId,
    this.color = 0,
    this.cancelled = false,
  });

  final String id;
  final String date;
  final String title;
  final String titleEn;
  final String? subtitle;
  final String? subtitleEn;
  final Kind kind;
  final HolidayType? holidayType;
  final String? eventId;
  final int color;
  final bool cancelled;
}

void _capYearCache(Map<Object?, Object?> cache, [int max = 400]) {
  if (cache.length >= max) cache.clear();
}

List<DateTime> _eachDay(DateTime start, DateTime end) {
  final out = <DateTime>[];
  var day = DateTime(start.year, start.month, start.day);
  final last = DateTime(end.year, end.month, end.day);
  while (!day.isAfter(last)) {
    out.add(day);
    day = addDays(day, 1);
  }
  return out;
}

const _pchumBenKm = 'ភ្ជុំបិណ្ឌ';
const _pchumBenFestivalKm = 'ព្រះរាជពិធីបុណ្យភ្ជុំបិណ្ឌ';
const _bhadrapadaKm = 'ភទ្របទ';
const _waxingKm = 'កើត';
const _waningKm = 'រោច';

Observance? _bhadrapadaObservance(String iso, LunarDay info) {
  if (info.khmerMonth != _bhadrapadaKm) return null;
  if (info.moonStatus == _waningKm && info.moonDay >= 1 && info.moonDay <= 14) {
    return Observance(
      id: 'kanben-$iso',
      date: iso,
      title: 'បិណ្ឌ ${khmerNum(info.moonDay)}',
      titleEn: 'Kan Ben ${info.moonDay}',
      subtitle: 'ពិធីបុណ្យភ្ជុំបិណ្ឌ',
      subtitleEn: 'Pchum Ben',
      kind: Kind.holiday,
      holidayType: HolidayType.traditional,
    );
  }
  if (info.moonStatus == _waxingKm && info.moonDay == 14) {
    return Observance(
      id: 'kantong-$iso',
      date: iso,
      title: 'សែនកន្ទោងទឹក',
      titleEn: 'Sen Kantong',
      subtitle: 'ពិធីបុណ្យភ្ជុំបិណ្ឌ',
      subtitleEn: 'Pchum Ben',
      kind: Kind.holiday,
      holidayType: HolidayType.traditional,
    );
  }
  return null;
}

typedef _BhadrapadaYear = ({List<Observance> kanBen, List<Observance> senKantong});

final _bhadrapadaCache = <int, _BhadrapadaYear>{};

_BhadrapadaYear _bhadrapadaOfYear(int year) {
  if (!isSupportedYear(year)) return (kanBen: const <Observance>[], senKantong: const <Observance>[]);
  final hit = _bhadrapadaCache[year];
  if (hit != null) return hit;
  final kanBen = <Observance>[];
  final senKantong = <Observance>[];
  for (final day in _eachDay(DateTime(year, 1, 1), DateTime(year, 12, 31))) {
    final iso = isoOf(day);
    final found = _bhadrapadaObservance(iso, lunarOf(day));
    if (found == null) continue;
    (found.id.startsWith('kanben-') ? kanBen : senKantong).add(found);
  }
  _capYearCache(_bhadrapadaCache);
  return _bhadrapadaCache[year] = (kanBen: kanBen, senKantong: senKantong);
}

List<Observance> kanBenOf(int year) => _bhadrapadaOfYear(year).kanBen;

List<Observance> senKantongOf(int year) => _bhadrapadaOfYear(year).senKantong;

String _eventSubtitle(CalendarEvent n, Lang lang) {
  if (n.allDay == true) return t(lang, 'allDay');
  if (n.startTime == null) return '';
  return '${n.startTime}${n.endTime != null ? '-${n.endTime}' : ''}';
}

({DateTime first, int span})? _spanOf(CalendarEvent e) {
  final first = parseIsoStrict(e.date);
  if (first == null) return null;
  var last = parseIsoStrict(e.endDate ?? e.date) ?? first;
  if (last.isBefore(first)) last = first;
  return (first: first, span: dayIndexOf(last) - dayIndexOf(first) + 1);
}

bool eventOccursOn(CalendarEvent e, DateTime day) {
  final range = _spanOf(e);
  return range != null && coversDay(range.first, range.span, e.repeat, day);
}

bool eventStartsOn(CalendarEvent e, DateTime day) {
  final range = _spanOf(e);
  if (range == null) return false;
  if (e.repeat.isEmpty) return dayIndexOf(day) == dayIndexOf(range.first);
  return startsOn(range.first, e.repeat, day);
}

List<DateTime> eventDaysIn(CalendarEvent e, DateTime from, DateTime to) {
  final range = _spanOf(e);
  if (range == null) return const [];
  final start = range.first.isAfter(from) ? range.first : from;
  var end = to;
  if (e.repeat.isEmpty) {
    final last = addDays(range.first, range.span - 1);
    if (last.isBefore(end)) end = last;
  }
  if (end.isBefore(start)) return const [];
  final days = _eachDay(start, end);
  if (e.repeat.isEmpty) return days;
  return days.where((d) => coversDay(range.first, range.span, e.repeat, d)).toList();
}

String eventNextDate(CalendarEvent e, DateTime from) {
  final range = _spanOf(e);
  if (range == null) return e.date;
  if (e.repeat.isEmpty) return e.date;
  if (coversDay(range.first, range.span, e.repeat, from)) return isoOf(from);
  final next = nextStart(range.first, e.repeat, from);
  return next == null ? e.date : isoOf(next);
}

List<Observance> _eventObservancesIn(List<CalendarEvent> events, DateTime windowStart, DateTime windowEnd) {
  final out = <Observance>[];
  for (final n in events) {
    final days = eventDaysIn(n, windowStart, windowEnd);
    if (days.isEmpty) continue;
    final sub = _eventSubtitle(n, Lang.km);
    final subEn = _eventSubtitle(n, Lang.en);
    for (final day in days) {
      final iso = isoOf(day);
      out.add(Observance(
        id: 'evt-${n.id}-$iso',
        date: iso,
        title: n.title,
        titleEn: n.title,
        subtitle: sub,
        subtitleEn: subEn,
        kind: Kind.event,
        eventId: n.id,
        color: n.color,
        cancelled: n.isCancelled,
      ));
    }
  }
  return out;
}

int _kindRank(Kind k) => k == Kind.holiday ? 0 : k == Kind.sil ? 1 : 2;

String holidayTypeLabel(HolidayType type, Lang lang) {
  if (type == HolidayType.public) return t(lang, 'holidayPublic');
  if (type == HolidayType.religious) return t(lang, 'holidayReligious');
  if (type == HolidayType.international) return t(lang, 'holidayInternational');
  return t(lang, 'holidayTraditional');
}

List<Observance> rangeObservances(DateTime start, DateTime end, List<CalendarEvent> events) {
  final span = clampToCalendar(start, end);
  if (span == null) return <Observance>[];
  final out = <Observance>[];
  final seen = <String, int>{};
  for (final day in _eachDay(span.start, span.end)) {
    final iso = isoOf(day);
    final info = dayInfo(iso);
    final hols = (info.holidays != null && info.holidays!.isNotEmpty) ? info.holidays! : holidaysOn(iso);
    final hasPchumBenFestival = hols.any((h) => h.nameKm == _pchumBenFestivalKm);
    for (final h in hols) {
      if (hasPchumBenFestival && h.nameKm == _pchumBenKm && h.type == HolidayType.religious) continue;
      final id = 'hol-$iso-${h.nameKm}';
      final at = seen[id];
      if (at != null) {
        if (h.type != HolidayType.public || out[at].holidayType == HolidayType.public) continue;
        out.removeAt(at);
        seen.updateAll((k, v) => v > at ? v - 1 : v);
      }
      seen[id] = out.length;
      out.add(Observance(
        id: id,
        date: iso,
        title: h.nameKm,
        titleEn: h.nameEn.isEmpty ? h.nameKm : h.nameEn,
        subtitle: holidayTypeLabel(h.type, Lang.km),
        subtitleEn: holidayTypeLabel(h.type, Lang.en),
        kind: Kind.holiday,
        holidayType: h.type,
      ));
    }
    final bhadrapada = _bhadrapadaObservance(iso, info);
    if (bhadrapada != null) out.add(bhadrapada);
    if (info.isSilDay) {
      final wax = info.moonStatus == _waxingKm ? 'waxing' : 'waning';
      out.add(Observance(
        id: 'sil-$iso',
        date: iso,
        title: 'ថ្ងៃសីល',
        titleEn: 'Sil day',
        subtitle: '${info.moonDayKhmer}${info.moonStatus} ខែ${info.khmerMonth}',
        subtitleEn: '${info.moonDay} $wax ${monthEn[info.khmerMonth] ?? info.khmerMonth}',
        kind: Kind.sil,
      ));
    }
  }
  out.addAll(_eventObservancesIn(events, span.start, span.end));
  out.sort((a, b) {
    final byDate = a.date.compareTo(b.date);
    if (byDate != 0) return byDate;
    final byKind = _kindRank(a.kind) - _kindRank(b.kind);
    if (byKind != 0) return byKind;
    return a.title.compareTo(b.title);
  });
  return out;
}

List<Observance> yearObservances(int year, [List<CalendarEvent> events = const []]) =>
    rangeObservances(DateTime(year, 1, 1), DateTime(year, 12, 31), events);

List<CalendarEvent>? _monthObsSource;
final _monthObsCache = <int, List<Observance>>{};

List<Observance> monthObservances(DateTime month, List<CalendarEvent> events) {
  if (!identical(events, _monthObsSource)) {
    _monthObsSource = events;
    _monthObsCache.clear();
  }
  final first = DateTime(month.year, month.month, 1);
  if (!isSupportedYear(first.year)) return const <Observance>[];
  final key = first.year * 12 + first.month - 1;
  if (_monthObsCache.length >= 600 && !_monthObsCache.containsKey(key)) _monthObsCache.clear();
  return _monthObsCache[key] ??= List<Observance>.unmodifiable(
    rangeObservances(first, DateTime(first.year, first.month + 1, 0), events),
  );
}

List<Observance> observancesOn(String iso, List<CalendarEvent> events) {
  final day = parseIsoStrict(iso);
  if (day == null) return <Observance>[];
  return rangeObservances(day, day, events);
}

String obsTitle(Observance o, Lang lang) => lang == Lang.en && o.titleEn.isNotEmpty ? o.titleEn : o.title;

String obsSub(Observance o, Lang lang) {
  final en = o.subtitleEn ?? '';
  final km = o.subtitle ?? '';
  if (lang == Lang.en && en.isNotEmpty) return en;
  return km;
}

String gregorianLabel(DateTime d, Lang lang) {
  final months = monthsOf(lang);
  return lang == Lang.en
      ? '${d.day} ${months[d.month - 1]} ${d.year}'
      : 'ថ្ងៃទី${d.day} ខែ${months[d.month - 1]} ឆ្នាំ${d.year}';
}

String lunarLabel(String iso, Lang lang) {
  final n = lunarOf(fromIso(iso));
  const wdayEn = {
    'អាទិត្យ': 'Sunday',
    'ចន្ទ': 'Monday',
    'អង្គារ': 'Tuesday',
    'ពុធ': 'Wednesday',
    'ព្រហស្បតិ៍': 'Thursday',
    'សុក្រ': 'Friday',
    'សៅរ៍': 'Saturday',
  };
  final wax = n.moonStatus == 'កើត' ? 'waxing' : 'waning';
  return lang == Lang.en
      ? '${wdayEn[n.dayOfWeek] ?? n.dayOfWeek} ${n.moonDay} $wax ${monthEn[n.khmerMonth] ?? n.khmerMonth} · B.E. ${n.buddhistEraYear}'
      : 'ថ្ងៃ${n.dayOfWeek} ${n.moonDayKhmer}${n.moonStatus} ខែ${n.khmerMonth} ព.ស. ${n.buddhistEraYearKhmer}';
}

String colorKind(Observance o) {
  if (o.kind == Kind.sil) return 'sil';
  if (o.kind == Kind.event) return 'event';
  if (o.holidayType == HolidayType.public) return 'sunday';
  return 'holiday';
}

final _holidayTypeCache = <String, Set<HolidayType>>{};

Set<HolidayType> holidayTypesOn(String iso) {
  final hit = _holidayTypeCache[iso];
  if (hit != null) return hit;
  final day = parseIsoStrict(iso);
  if (day == null) return const <HolidayType>{};
  final types = <HolidayType>{for (final h in holidaysOn(iso)) h.type};
  if (_bhadrapadaObservance(iso, lunarOf(day)) != null) types.add(HolidayType.traditional);
  if (_holidayTypeCache.length > 4000) _holidayTypeCache.clear();
  return _holidayTypeCache[iso] = types;
}

bool isPublicHoliday(String iso) => holidayTypesOn(iso).contains(HolidayType.public);

bool isObservanceHoliday(String iso) => holidayTypesOn(iso).any((t) => t != HolidayType.public);

List<Observance> holidayObservancesOn(String iso) =>
    observancesOn(iso, const []).where((o) => o.kind == Kind.holiday).toList();

List<Observance> holidayObservancesOfYear(int year) =>
    yearObservances(year, const []).where((o) => o.kind == Kind.holiday).toList();

String dayTone(String iso, bool inMonth) {
  if (!inMonth) return 'muted';
  final day = parseIsoStrict(iso);
  if (day == null) return 'muted';
  if (isPublicHoliday(iso)) return 'sunday';
  if (isObservanceHoliday(iso)) return 'holiday';
  if (day.weekday % 7 == 0) return 'sunday';
  return 'default';
}

const _markSetLimitDays = 400;

List<CalendarEvent>? _markSource;
Set<String> _markDates = const {};
List<({int first, int last})> _markRanges = const [];
List<CalendarEvent> _markRepeats = const [];

void _rebuildMarks(List<CalendarEvent> events) {
  final dates = <String>{};
  final ranges = <({int first, int last})>[];
  final repeats = <CalendarEvent>[];
  for (final e in events) {
    if (e.repeat.isNotEmpty) {
      repeats.add(e);
      continue;
    }
    final first = parseIsoStrict(e.date);
    if (first == null) continue;
    var last = parseIsoStrict(e.endDate ?? e.date) ?? first;
    if (last.isBefore(first)) last = first;
    final length = dayIndexOf(last) - dayIndexOf(first) + 1;
    if (length <= _markSetLimitDays) {
      for (final day in _eachDay(first, last)) {
        dates.add(isoOf(day));
      }
    } else {
      ranges.add((first: dayIndexOf(first), last: dayIndexOf(last)));
    }
  }
  _markDates = dates;
  _markRanges = ranges;
  _markRepeats = repeats;
}

bool hasDayMark(String iso, List<CalendarEvent> events) {
  if (!identical(events, _markSource)) {
    _markSource = events;
    _rebuildMarks(events);
  }
  if (_markDates.contains(iso)) return true;
  if (_markRanges.isEmpty && _markRepeats.isEmpty) return false;
  final day = parseIsoStrict(iso);
  if (day == null) return false;
  final index = dayIndexOf(day);
  if (_markRanges.any((r) => index >= r.first && index <= r.last)) return true;
  return _markRepeats.any((e) => eventOccursOn(e, day));
}
