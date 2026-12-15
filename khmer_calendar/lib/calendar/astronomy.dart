/// Sun and moon timings from Jean Meeus, "Astronomical Algorithms" (2nd ed.).
///
/// Used where a date depends on the sky rather than on a table: equinoxes, solstices, Qingming and
/// the Chinese calendar outside the years its table covers. All results are whole days in a time
/// zone, so a small error in the minute does not matter except in the rare case of an event that
/// happens within minutes of midnight.
library;

import 'dart:math';

const _rad = pi / 180;
const _unixJulianDay = 2440587.5;

/// Offset from UTC of the Chinese calendar day. China used Beijing local time until 1928.
double chinaOffsetHours(int year) => year >= 1929 ? 8 : 7 + 45.6667 / 60;

/// Offset from UTC of Cambodia.
const cambodiaOffsetHours = 7.0;

double julianDayOf(int year, int month, int day) => DateTime.utc(year, month, day).millisecondsSinceEpoch / 86400000 + _unixJulianDay;

/// Days since 1 January 1970 of the calendar day that holds the Julian day [jdUt] in a zone.
int dayNumberOf(double jdUt, double offsetHours) => (jdUt - _unixJulianDay + offsetHours / 24).floor();

/// Delta T in seconds (Espenak and Meeus): terrestrial time minus universal time.
double deltaTSeconds(double year) {
  double poly(double t, List<double> c) {
    var sum = 0.0;
    for (var i = c.length - 1; i >= 0; i -= 1) {
      sum = sum * t + c[i];
    }
    return sum;
  }

  if (year < -500) {
    final u = (year - 1820) / 100;
    return -20 + 32 * u * u;
  }
  if (year < 500) {
    return poly(year / 100, [10583.6, -1014.41, 33.78311, -5.952053, -0.1798452, 0.022174192, 0.0090316521]);
  }
  if (year < 1600) {
    return poly((year - 1000) / 100, [1574.2, -556.01, 71.23472, 0.319781, -0.8503463, -0.005050998, 0.0083572073]);
  }
  if (year < 1700) {
    final t = year - 1600;
    return 120 - 0.9808 * t - 0.01532 * t * t + t * t * t / 7129;
  }
  if (year < 1800) {
    return poly(year - 1700, [8.83, 0.1603, -0.0059285, 0.00013336, -1 / 1174000]);
  }
  if (year < 1860) {
    return poly(year - 1800, [13.72, -0.332447, 0.0068612, 0.0041116, -0.00037436, 0.0000121272, -0.0000001699, 0.000000000875]);
  }
  if (year < 1900) {
    return poly(year - 1860, [7.62, 0.5737, -0.251754, 0.01680668, -0.0004473624, 1 / 233174]);
  }
  if (year < 1920) {
    return poly(year - 1900, [-2.79, 1.494119, -0.0598939, 0.0061966, -0.000197]);
  }
  if (year < 1941) {
    return poly(year - 1920, [21.20, 0.84493, -0.076100, 0.0020936]);
  }
  if (year < 1961) {
    return poly(year - 1950, [29.07, 0.407, -1 / 233, 1 / 2547]);
  }
  if (year < 1986) {
    return poly(year - 1975, [45.45, 1.067, -1 / 260, -1 / 718]);
  }
  if (year < 2005) {
    return poly(year - 2000, [63.86, 0.3345, -0.060374, 0.0017275, 0.000651814, 0.00002373599]);
  }
  if (year < 2050) {
    return poly(year - 2000, [62.92, 0.32217, 0.005589]);
  }
  if (year < 2150) {
    final u = (year - 1820) / 100;
    return -20 + 32 * u * u - 0.5628 * (2150 - year);
  }
  final u = (year - 1820) / 100;
  return -20 + 32 * u * u;
}

double _yearOfJd(double jd) => 2000 + (jd - 2451545) / 365.2425;

/// Universal time Julian day of a moment given in terrestrial time.
double jdUtOfJde(double jde) => jde - deltaTSeconds(_yearOfJd(jde)) / 86400;

double _normalize(double degrees) => degrees - 360 * (degrees / 360).floor();

/// Apparent ecliptic longitude of the sun in degrees (Meeus, chapter 25) at a terrestrial time.
double sunLongitude(double jde) {
  final t = (jde - 2451545) / 36525;
  final l0 = 280.46646 + 36000.76983 * t + 0.0003032 * t * t;
  final m = (357.52911 + 35999.05029 * t - 0.0001537 * t * t) * _rad;
  final c = (1.914602 - 0.004817 * t - 0.000014 * t * t) * sin(m) + (0.019993 - 0.000101 * t) * sin(2 * m) + 0.000289 * sin(3 * m);
  final omega = (125.04 - 1934.136 * t) * _rad;
  return _normalize(l0 + c - 0.00569 - 0.00478 * sin(omega));
}

/// The terrestrial time at which the sun reaches [degrees] of ecliptic longitude in [year]
/// (0 is the March equinox, 90 the June solstice, 270 the December solstice).
double jdeOfSunLongitude(int year, double degrees) {
  var jde = julianDayOf(year, 3, 20) + 12 / 24 + (_normalize(degrees)) / 360 * 365.2422;
  for (var i = 0; i < 8; i += 1) {
    var delta = sunLongitude(jde) - degrees;
    delta = (delta + 180) - 360 * ((delta + 180) / 360).floor() - 180;
    jde -= delta / 0.9856474;
  }
  return jde;
}

/// The day (in a time zone, counted from 1970) on which the sun reaches [degrees] in [year].
int solarTermDay(int year, double degrees, double offsetHours) =>
    dayNumberOf(jdUtOfJde(jdeOfSunLongitude(year, degrees)), offsetHours);

const _seasonTerms = <List<double>>[
  [485, 324.96, 1934.136],
  [203, 337.23, 32964.467],
  [199, 342.08, 20.186],
  [182, 27.85, 445267.112],
  [156, 73.14, 45036.886],
  [136, 171.52, 22518.443],
  [77, 222.54, 65928.934],
  [74, 296.72, 3034.906],
  [70, 243.58, 9037.513],
  [58, 119.81, 33718.147],
  [52, 297.17, 150.678],
  [50, 21.02, 2281.226],
  [45, 247.54, 29929.562],
  [44, 325.15, 31555.956],
  [29, 60.93, 4443.417],
  [18, 155.12, 67555.328],
  [17, 288.79, 4562.452],
  [16, 198.04, 62894.029],
  [14, 199.76, 31436.921],
  [12, 95.39, 14577.848],
  [12, 287.11, 31931.756],
  [12, 320.81, 34777.259],
  [9, 227.73, 1222.114],
  [8, 15.45, 16859.074],
];

/// A season start: 0 March equinox, 1 June solstice, 2 September equinox, 3 December solstice.
/// Meeus, chapter 27. Returns the Julian day in universal time.
double seasonJdUt(int year, int season) {
  final y = (year - 2000) / 1000;
  final y2 = y * y, y3 = y2 * y, y4 = y2 * y2;
  final mean = switch (season) {
    0 => 2451623.80984 + 365242.37404 * y + 0.05169 * y2 - 0.00411 * y3 - 0.00057 * y4,
    1 => 2451716.56767 + 365241.62603 * y + 0.00325 * y2 + 0.00888 * y3 - 0.00030 * y4,
    2 => 2451810.21715 + 365242.01767 * y - 0.11575 * y2 + 0.00337 * y3 + 0.00078 * y4,
    _ => 2451900.05952 + 365242.74049 * y - 0.06223 * y2 - 0.00823 * y3 + 0.00032 * y4,
  };
  final t = (mean - 2451545) / 36525;
  final w = (35999.373 * t - 2.47) * _rad;
  final dl = 1 + 0.0334 * cos(w) + 0.0007 * cos(2 * w);
  var s = 0.0;
  for (final term in _seasonTerms) {
    s += term[0] * cos((term[1] + term[2] * t) * _rad);
  }
  return jdUtOfJde(mean + 0.00001 * s / dl);
}

/// The calendar day (a `DateTime` at midnight) of a season start in a time zone.
DateTime seasonDate(int year, int season, double offsetHours) {
  final day = dayNumberOf(seasonJdUt(year, season), offsetHours);
  final date = DateTime.utc(1970, 1, 1).add(Duration(days: day));
  return DateTime(date.year, date.month, date.day);
}

/// The terrestrial time of new moon number [k] (0 is the first one of the year 2000). Meeus, chapter 49.
double newMoonJde(int k) {
  final t = k / 1236.85;
  final t2 = t * t, t3 = t2 * t, t4 = t3 * t;
  final e = 1 - 0.002516 * t - 0.0000074 * t2;
  final m = (2.5534 + 29.10535670 * k - 0.0000014 * t2 - 0.00000011 * t3) * _rad;
  final mm = (201.5643 + 385.81693528 * k + 0.0107582 * t2 + 0.00001238 * t3 - 0.000000058 * t4) * _rad;
  final f = (160.7108 + 390.67050284 * k - 0.0016118 * t2 - 0.00000227 * t3 + 0.000000011 * t4) * _rad;
  final omega = (124.7746 - 1.56375588 * k + 0.0020672 * t2 + 0.00000215 * t3) * _rad;
  var jde = 2451550.09766 + 29.530588861 * k + 0.00015437 * t2 - 0.00000015 * t3 + 0.00000000073 * t4;
  jde += -0.40720 * sin(mm) +
      0.17241 * e * sin(m) +
      0.01608 * sin(2 * mm) +
      0.01039 * sin(2 * f) +
      0.00739 * e * sin(mm - m) -
      0.00514 * e * sin(mm + m) +
      0.00208 * e * e * sin(2 * m) -
      0.00111 * sin(mm - 2 * f) -
      0.00057 * sin(mm + 2 * f) +
      0.00056 * e * sin(2 * mm + m) -
      0.00042 * sin(3 * mm) +
      0.00042 * e * sin(m + 2 * f) +
      0.00038 * e * sin(m - 2 * f) -
      0.00024 * e * sin(2 * mm - m) -
      0.00017 * sin(omega) -
      0.00007 * sin(mm + 2 * m) +
      0.00004 * sin(2 * mm - 2 * f) +
      0.00004 * sin(3 * m) +
      0.00003 * sin(mm + m - 2 * f) +
      0.00003 * sin(2 * mm + 2 * f) -
      0.00003 * sin(mm + m + 2 * f) +
      0.00003 * sin(mm - m + 2 * f) -
      0.00002 * sin(mm - m - 2 * f) -
      0.00002 * sin(3 * mm + m) +
      0.00002 * sin(4 * mm);
  final extra = <List<double>>[
    [299.77 + 0.107408 * k - 0.009173 * t2, 0.000325],
    [251.88 + 0.016321 * k, 0.000165],
    [251.83 + 26.651886 * k, 0.000164],
    [349.42 + 36.412478 * k, 0.000126],
    [84.66 + 18.206239 * k, 0.000110],
    [141.74 + 53.303771 * k, 0.000062],
    [207.14 + 2.453732 * k, 0.000060],
    [154.84 + 7.306860 * k, 0.000056],
    [34.52 + 27.261239 * k, 0.000047],
    [207.19 + 0.121824 * k, 0.000042],
    [291.34 + 1.844379 * k, 0.000040],
    [161.72 + 24.198154 * k, 0.000037],
    [239.56 + 25.513099 * k, 0.000035],
    [331.55 + 3.592518 * k, 0.000023],
  ];
  for (final a in extra) {
    jde += a[1] * sin(a[0] * _rad);
  }
  return jde;
}

/// The day (in a time zone, counted from 1970) of new moon number [k].
int newMoonDay(int k, double offsetHours) => dayNumberOf(jdUtOfJde(newMoonJde(k)), offsetHours);

/// The number of the last new moon that falls on or before [day] in a zone.
int newMoonOnOrBefore(int day, double offsetHours) {
  var k = ((day + _unixJulianDay - 2451550.09766) / 29.530588861).floor();
  while (newMoonDay(k, offsetHours) > day) {
    k -= 1;
  }
  while (newMoonDay(k + 1, offsetHours) <= day) {
    k += 1;
  }
  return k;
}
