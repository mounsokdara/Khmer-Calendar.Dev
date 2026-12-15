import 'astronomy.dart';
class ChineseLunar {
  const ChineseLunar({
    required this.year,
    required this.month,
    required this.day,
    required this.isLeap,
  });

  final int year;
  final int month;
  final int day;
  final bool isLeap;
}

const _lunarWords = <int>[
  0x04bd8, 0x04ae0, 0x0a570, 0x054d5, 0x0d260, 0x0d950, 0x16554, 0x056a0, 0x09ad0, 0x055d2,
  0x04ae0, 0x0a5b6, 0x0a4d0, 0x0d250, 0x1d255, 0x0b540, 0x0d6a0, 0x0ada2, 0x095b0, 0x14977,
  0x04970, 0x0a4b0, 0x0b4b5, 0x06a50, 0x06d40, 0x1ab54, 0x02b60, 0x09570, 0x052f2, 0x04970,
  0x06566, 0x0d4a0, 0x0ea50, 0x06e95, 0x05ad0, 0x02b60, 0x186e3, 0x092e0, 0x1c8d7, 0x0c950,
  0x0d4a0, 0x1d8a6, 0x0b550, 0x056a0, 0x1a5b4, 0x025d0, 0x092d0, 0x0d2b2, 0x0a950, 0x0b557,
  0x06ca0, 0x0b550, 0x15355, 0x04da0, 0x0a5b0, 0x14573, 0x052b0, 0x0a9a8, 0x0e950, 0x06aa0,
  0x0aea6, 0x0ab50, 0x04b60, 0x0aae4, 0x0a570, 0x05260, 0x0f263, 0x0d950, 0x05b57, 0x056a0,
  0x096d0, 0x04dd5, 0x04ad0, 0x0a4d0, 0x0d4d4, 0x0d250, 0x0d558, 0x0b540, 0x0b6a0, 0x195a6,
  0x095b0, 0x049b0, 0x0a974, 0x0a4b0, 0x0b27a, 0x06a50, 0x06d40, 0x0af46, 0x0ab60, 0x09570,
  0x04af5, 0x04970, 0x064b0, 0x074a3, 0x0ea50, 0x06b58, 0x05ac0, 0x0ab60, 0x096d5, 0x092e0,
  0x0c960, 0x0d954, 0x0d4a0, 0x0da50, 0x07552, 0x056a0, 0x0abb7, 0x025d0, 0x092d0, 0x0cab5,
  0x0a950, 0x0b4a0, 0x0baa4, 0x0ad50, 0x055d9, 0x04ba0, 0x0a5b0, 0x15176, 0x052b0, 0x0a930,
  0x07954, 0x06aa0, 0x0ad50, 0x05b52, 0x04b60, 0x0a6e6, 0x0a4e0, 0x0d260, 0x0ea65, 0x0d530,
  0x05aa0, 0x076a3, 0x096d0, 0x04afb, 0x04ad0, 0x0a4d0, 0x1d0b6, 0x0d250, 0x0d520, 0x0dd45,
  0x0b5a0, 0x056d0, 0x055b2, 0x049b0, 0x0a577, 0x0a4b0, 0x0aa50, 0x1b255, 0x06d20, 0x0ada0,
  0x14b63, 0x09370, 0x049f8, 0x04970, 0x064b0, 0x168a6, 0x0ea50, 0x06b20, 0x1a6c4, 0x0aae0,
  0x092e0, 0x0d2e3, 0x0c960, 0x0d557, 0x0d4a0, 0x0da50, 0x05d55, 0x056a0, 0x0a6d0, 0x055d4,
  0x052d0, 0x0a9b8, 0x0a950, 0x0b4a0, 0x0b6a6, 0x0ad50, 0x055a0, 0x0aba4, 0x0a5b0, 0x052b0,
  0x0b273, 0x06930, 0x07337, 0x06aa0, 0x0ad50, 0x14b55, 0x04b60, 0x0a570, 0x054e4, 0x0d160,
  0x0e968, 0x0d520, 0x0daa0, 0x16aa6, 0x056d0, 0x04ae0, 0x0a9d4, 0x0a4d0, 0x0d150, 0x0f252,
  0x0d520,
];

int _word(int year) => _lunarWords[year - 1900];

int _monthDays(int year, int month) => (_word(year) & (0x10000 >> month)) != 0 ? 30 : 29;

int _leapMonth(int year) => _word(year) & 0xf;

int _leapDays(int year) {
  if (_leapMonth(year) == 0) return 0;
  return (_word(year) & 0x10000) != 0 ? 30 : 29;
}

int _yearDays(int year) {
  var sum = 348;
  for (var i = 0x8000; i > 0x8; i >>= 1) {
    if ((_word(year) & i) != 0) sum += 1;
  }
  return sum + _leapDays(year);
}


ChineseLunar? chineseLunarFromTable(int year, int month, int day) {
  if (year < 1900 || year > 2100) return null;
  var offset = DateTime.utc(year, month, day).difference(DateTime.utc(1900, 1, 31)).inDays;
  if (offset < 0) return null;

  var lunarYear = 1900;
  while (lunarYear <= 2100) {
    final days = _yearDays(lunarYear);
    if (offset < days) break;
    offset -= days;
    lunarYear += 1;
  }
  if (lunarYear > 2100) return null;

  final leap = _leapMonth(lunarYear);
  final months = <({int month, int days, bool leap})>[];
  for (var m = 1; m <= 12; m += 1) {
    months.add((month: m, days: _monthDays(lunarYear, m), leap: false));
    if (m == leap) {
      months.add((month: m, days: _leapDays(lunarYear), leap: true));
    }
  }

  var lunarMonth = 1;
  var isLeap = false;
  for (final slot in months) {
    if (offset < slot.days) {
      lunarMonth = slot.month;
      isLeap = slot.leap;
      break;
    }
    offset -= slot.days;
  }

  return ChineseLunar(year: lunarYear, month: lunarMonth, day: offset + 1, isLeap: isLeap);
}

class _Interval {
  _Interval(this.starts, this.labels);

  /// First day of each month from the one that holds the December solstice of the year before,
  /// and one more entry: the first day of the month that holds the next December solstice.
  final List<int> starts;

  /// Month number, leap flag and Chinese year of every month in [starts] (but the last).
  final List<({int year, int month, bool leap})> labels;
}

final _intervals = <int, _Interval>{};

/// The months between the December solstice of [solsticeYear] - 1 and that of [solsticeYear].
/// A Chinese month starts on the day of a new moon; the month that holds the solstice is month 11;
/// when there are 13 months between two solstices the first one without a principal solar term
/// (the sun passing a multiple of 30 degrees) is the leap month.
_Interval _intervalOf(int solsticeYear) {
  final hit = _intervals[solsticeYear];
  if (hit != null) return hit;
  final zone = chinaOffsetHours(solsticeYear);
  final first = newMoonOnOrBefore(solarTermDay(solsticeYear - 1, 270, zone), zone);
  final last = newMoonOnOrBefore(solarTermDay(solsticeYear, 270, zone), zone);
  final count = last - first;
  final starts = [for (var k = first; k <= last; k += 1) newMoonDay(k, zone)];

  // Days of the principal terms 270, 300, ... 240 (twelve of them) after the first solstice.
  final terms = <int>[];
  for (var i = 0; i < 12; i += 1) {
    final degrees = (270 + 30 * i) % 360;
    final termYear = (270 + 30 * i) >= 360 ? solsticeYear : solsticeYear - 1;
    terms.add(solarTermDay(termYear, degrees.toDouble(), zone));
  }

  var leapAt = -1;
  if (count == 13) {
    for (var i = 1; i < count; i += 1) {
      final has = terms.any((day) => day >= starts[i] && day < starts[i + 1]);
      if (!has) {
        leapAt = i;
        break;
      }
    }
  }

  final labels = <({int year, int month, bool leap})>[];
  var month = 11;
  var year = solsticeYear - 1;
  for (var i = 0; i < count; i += 1) {
    if (i == 0) {
      labels.add((year: year, month: month, leap: false));
      continue;
    }
    if (i == leapAt) {
      labels.add((year: year, month: month, leap: true));
      continue;
    }
    month = month == 12 ? 1 : month + 1;
    if (month == 1) year += 1;
    labels.add((year: year, month: month, leap: false));
  }
  return _intervals[solsticeYear] = _Interval(starts, labels);
}

/// The Chinese date worked out from the sun and the moon, for years the table does not cover.
ChineseLunar chineseLunarByAstronomy(int year, int month, int day) {
  final number = DateTime.utc(year, month, day).millisecondsSinceEpoch ~/ 86400000;
  var interval = _intervalOf(year);
  if (number >= interval.starts.last) interval = _intervalOf(year + 1);
  var index = interval.labels.length - 1;
  for (var i = 0; i < interval.labels.length; i += 1) {
    if (number < interval.starts[i + 1]) {
      index = i;
      break;
    }
  }
  final label = interval.labels[index];
  return ChineseLunar(year: label.year, month: label.month, day: number - interval.starts[index] + 1, isLeap: label.leap);
}

/// The Chinese date of a day: from the 1900-2100 table where it has one, from the sky otherwise.
ChineseLunar? solarToChineseLunar(int year, int month, int day) {
  if (year >= 1900 && year <= 2100) {
    final fromTable = chineseLunarFromTable(year, month, day);
    if (fromTable != null) return fromTable;
  }
  if (year < 1 || year > 9999) return null;
  return chineseLunarByAstronomy(year, month, day);
}
