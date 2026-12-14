/// Low precision sun and moon positions (Meeus), enough to tell on which day an event falls.
library;

import 'dart:math';

const _chinaOffset = 8 / 24;
const _unixJulianDay = 2440587.5;

/// Days from 1 January 1970 to the given date.
int epochDayOf(int year, int month, int day) => DateTime.utc(year, month, day).millisecondsSinceEpoch ~/ 86400000;

/// Delta T in days: how far the astronomical time scale runs ahead of clock time.
double _deltaT(double jd) {
  final u = (2000 + (jd - 2451545) / 365.2425 - 1820) / 100;
  return (-20 + 32 * u * u) / 86400;
}

/// The day in China (UTC+8), counted from 1970, of the astronomical moment [jd].
int _chinaDay(double jd) => (jd - _deltaT(jd) + _chinaOffset - _unixJulianDay).floor();

/// Ecliptic longitude of the sun in degrees at the Julian day [jd].
double _sunLongitude(double jd) {
  final t = (jd - 2451545) / 36525;
  final mean = 280.46646 + 36000.76983 * t + 0.0003032 * t * t;
  final m = (357.52911 + 35999.05029 * t - 0.0001537 * t * t) * pi / 180;
  final c = (1.914602 - 0.004817 * t) * sin(m) + (0.019993 - 0.000101 * t) * sin(2 * m) + 0.000289 * sin(3 * m);
  return (mean + c - 0.00569) % 360;
}

/// Sun longitude as a China day [epochDay] begins.
double sunLongitudeAtChinaMidnight(int epochDay) {
  final jd = epochDay + _unixJulianDay - _chinaOffset;
  return _sunLongitude(jd + _deltaT(jd));
}

/// The China day on which the sun reaches [degrees], within 40 days from the given date.
int chinaDayOfSunLongitude(int degrees, int year, int month, int day) {
  var low = epochDayOf(year, month, day) + _unixJulianDay;
  var high = low + 40;
  for (var i = 0; i < 30; i += 1) {
    final mid = (low + high) / 2;
    if ((_sunLongitude(mid) - degrees + 180) % 360 < 180) {
      low = mid;
    } else {
      high = mid;
    }
  }
  return _chinaDay(low);
}

/// The China day of new moon number [k], counted from January 2000.
int newMoonDay(int k) {
  final t = k / 1236.85;
  const rad = pi / 180;
  final e = 1 - 0.002516 * t - 0.0000074 * t * t;
  final m = (2.5534 + 29.1053567 * k - 0.0000014 * t * t) * rad;
  final mm = (201.5643 + 385.81693528 * k + 0.0107582 * t * t) * rad;
  final f = (160.7108 + 390.67050284 * k - 0.0016118 * t * t) * rad;
  return _chinaDay(2451550.09766 +
      29.530588861 * k +
      0.00015437 * t * t -
      0.00000015 * t * t * t -
      0.4072 * sin(mm) +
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
      0.00038 * e * sin(m - 2 * f));
}

/// The number of the new moon that starts the lunar month holding [epochDay].
int newMoonOnOrBefore(int epochDay) {
  var k = ((epochDay + _unixJulianDay - 2451550.09766) / 29.530588861).floor() + 1;
  while (newMoonDay(k) > epochDay) {
    k -= 1;
  }
  return k;
}
