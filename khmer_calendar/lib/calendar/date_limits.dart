import '../dates.dart';

final calendarFirstDay = DateTime(calendarStartYear, 1, 1);
final calendarLastDay = DateTime(calendarEndYear, 12, 31);

bool isSupportedYear(int year) => year >= calendarStartYear && year <= calendarEndYear;

bool isSupportedDay(DateTime day) => isSupportedYear(day.year);

final _isoShape = RegExp(r'^(\d{1,4})-(\d{1,2})-(\d{1,2})$');

DateTime? parseIsoStrict(String? iso) {
  if (iso == null) return null;
  final hit = _isoShape.firstMatch(iso.trim());
  if (hit == null) return null;
  final year = int.parse(hit.group(1)!);
  final month = int.parse(hit.group(2)!);
  final day = int.parse(hit.group(3)!);
  if (!isSupportedYear(year)) return null;
  if (month < 1 || month > 12) return null;
  if (day < 1 || day > daysInMonth(DateTime(year, month, 1))) return null;
  return DateTime(year, month, day);
}

({DateTime start, DateTime end})? clampToCalendar(DateTime start, DateTime end) {
  var first = DateTime(start.year, start.month, start.day);
  var last = DateTime(end.year, end.month, end.day);
  if (first.isBefore(calendarFirstDay)) first = calendarFirstDay;
  if (last.isAfter(calendarLastDay)) last = calendarLastDay;
  if (last.isBefore(first)) return null;
  return (start: first, end: last);
}
