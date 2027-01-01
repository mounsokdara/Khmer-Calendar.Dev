import 'chhankitek.dart';

const repeatIds = ['', 'daily', 'weekly', 'monthly', 'yearly', 'lunar'];

const _asadha = 'អាសាឍ';
const _firstAsadha = 'បឋមាសាឍ';
const _secondAsadha = 'ទុតិយាសាឍ';
const _waning = 'រោច';
const _maxRepeatSpan = 31;
const _lastYear = 9999;

int _serial(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

DateTime _shift(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

int _clampDay(int wanted, int year, int month) {
  final last = DateTime(year, month + 1, 0).day;
  return wanted < last ? wanted : last;
}

bool startsOn(DateTime first, String repeat, DateTime day) {
  final gap = _serial(day) - _serial(first);
  if (gap < 0) return false;
  if (gap == 0) return true;
  switch (repeat) {
    case 'daily':
      return true;
    case 'weekly':
      return gap % 7 == 0;
    case 'monthly':
      return day.day == _clampDay(first.day, day.year, day.month);
    case 'yearly':
      return day.month == first.month && day.day == _clampDay(first.day, day.year, day.month);
    case 'lunar':
      return gap > 300 && _sameLunarDay(first, day);
  }
  return false;
}

bool _sameLunarDay(DateTime first, DateTime day) {
  if (day.year >= _lastYear) return false;
  final a = lunarOf(first);
  final b = lunarOf(day);
  final wanted = a.khmerMonth == _firstAsadha || a.khmerMonth == _secondAsadha ? _asadha : a.khmerMonth;
  final month = b.khmerMonth == _secondAsadha ? _asadha : b.khmerMonth;
  if (wanted != month || a.moonStatus != b.moonStatus) return false;
  if (a.moonDay == b.moonDay) return true;
  if (a.moonStatus != _waning || a.moonDay != 15 || b.moonDay != 14) return false;
  return lunarOf(_shift(day, 1)).moonStatus != _waning;
}

bool coversDay(DateTime first, int span, String repeat, DateTime day) {
  if (repeat.isEmpty) {
    final gap = _serial(day) - _serial(first);
    return gap >= 0 && gap < span;
  }
  final reach = span > _maxRepeatSpan ? _maxRepeatSpan : span;
  for (var back = 0; back < reach; back++) {
    if (startsOn(first, repeat, _shift(day, -back))) return true;
  }
  return false;
}

DateTime? nextStart(DateTime first, String repeat, DateTime from) {
  if (_serial(first) >= _serial(from)) return first;
  if (repeat.isEmpty) return null;
  for (var i = 0; i < 800; i++) {
    final day = _shift(from, i);
    if (day.year > _lastYear) return null;
    if (startsOn(first, repeat, day)) return day;
  }
  return null;
}
