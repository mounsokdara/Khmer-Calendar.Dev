import 'package:flutter/material.dart';

import '../custom_components/scroll_picker.dart';
import '../dates.dart';
import '../i18n.dart';
import '../store.dart';

/// The month + year scroll picker dialog. Returns the first day of the chosen month, or null if cancelled.
///
/// [minYear]/[maxYear] bound the year column (defaults to the full calendar range).
Future<DateTime?> pickMonthYearWheel(
  BuildContext context, {
  required Lang lang,
  required int year,
  required int month,
  int minYear = calendarStartYear,
  int maxYear = calendarEndYear,
}) async {
  final lo = minYear;
  final hi = maxYear < lo ? lo : maxYear;
  final months = monthsOf(lang);
  final years = [for (var y = lo; y <= hi; y++) '$y'];
  final yIndex = year.clamp(lo, hi) - lo;
  final picked = await showScrollPickerDialog(
    context,
    title: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(t(lang, 'wheelTitleMonthYear'), maxLines: 1),
    ),
    initialIndices: [(month - 1).clamp(0, 11), yIndex],
    columnsBuilder: (_) => [
      ScrollPickerColumnSpec(
        labels: months,
        matcher: (q, _) => monthIndexFromQuery(q),
        maxTypedLength: 24,
      ),
      ScrollPickerColumnSpec(
        labels: years,
        matcher: ScrollPickerMatchers.number,
        keyboardType: TextInputType.number,
      ),
    ],
    confirmLabel: t(lang, 'change'),
  );
  if (picked == null) return null;
  return DateTime(lo + picked[1], picked[0] + 1, 1);
}


/// Day + month + year scroll picker. Returns the chosen date, or null if cancelled.
Future<DateTime?> pickDayMonthYearWheel(
  BuildContext context, {
  required Lang lang,
  required DateTime initial,
  int minYear = calendarStartYear,
  int maxYear = calendarEndYear,
}) async {
  final lo = minYear;
  final hi = maxYear < lo ? lo : maxYear;
  final months = monthsOf(lang);
  final years = [for (var y = lo; y <= hi; y++) '$y'];
  final yIndex = initial.year.clamp(lo, hi) - lo;
  final maxDay0 = daysInMonth(DateTime(lo + yIndex, initial.month, 1));
  final dayIndex = (initial.day - 1).clamp(0, maxDay0 - 1);
  final picked = await showScrollPickerDialog(
    context,
    title: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(t(lang, 'wheelTitleDayMonthYear'), maxLines: 1),
    ),
    initialIndices: [dayIndex, (initial.month - 1).clamp(0, 11), yIndex],
    columnsBuilder: (selected) {
      final maxDay = daysInMonth(DateTime(lo + selected[2], selected[1] + 1, 1));
      return [
        ScrollPickerColumnSpec(
          labels: [for (var d = 1; d <= maxDay; d++) '$d'],
          flex: 2,
          matcher: ScrollPickerMatchers.number,
          keyboardType: TextInputType.number,
        ),
        ScrollPickerColumnSpec(
          labels: months,
          flex: 3,
          matcher: (q, _) => monthIndexFromQuery(q),
          maxTypedLength: 24,
        ),
        ScrollPickerColumnSpec(
          labels: years,
          flex: 2,
          matcher: ScrollPickerMatchers.number,
          keyboardType: TextInputType.number,
        ),
      ];
    },
    confirmLabel: t(lang, 'change'),
    width: 360,
  );
  if (picked == null) return null;
  final maxDay = daysInMonth(DateTime(lo + picked[2], picked[1] + 1, 1));
  final day = (picked[0] + 1).clamp(1, maxDay);
  return DateTime(lo + picked[2], picked[1] + 1, day);
}

Future<void> showDayWheel(BuildContext context, {required AppStore store}) async {
  final cursor = fromIso(store.cursor);
  final picked = await pickDayMonthYearWheel(context, lang: store.lang, initial: cursor);
  if (picked == null) return;
  store.setCursor(isoOf(picked));
}

Future<void> showMonthWheel(BuildContext context, {required AppStore store}) async {
  final cursor = fromIso(store.cursor);
  final picked = await pickMonthYearWheel(context, lang: store.lang, year: cursor.year, month: cursor.month);
  if (picked == null) return;
  store.setCursor(isoOf(picked));
}

Future<int?> showYearWheel(BuildContext context, {required Lang lang, required int year, String? title}) async {
  final years = [for (var y = calendarStartYear; y <= calendarEndYear; y++) '$y'];
  final picked = await showScrollPickerDialog(
    context,
    title: Text(title ?? t(lang, 'wheelTitleEventYear')),
    initialIndices: [year.clamp(calendarStartYear, calendarEndYear) - calendarStartYear],
    columnsBuilder: (_) => [
      ScrollPickerColumnSpec(
        labels: years,
        matcher: ScrollPickerMatchers.number,
        keyboardType: TextInputType.number,
      ),
    ],
    confirmLabel: t(lang, 'change'),
    cancelLabel: t(lang, 'cancel'),
    width: 280,
  );
  if (picked == null) return null;
  return calendarStartYear + picked[0];
}
