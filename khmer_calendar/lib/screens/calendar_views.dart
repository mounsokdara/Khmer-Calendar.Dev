import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';

import '../calendar/chhankitek.dart';
import '../calendar/observances.dart';
import '../dates.dart';
import '../i18n.dart';
import '../notify/kinds.dart' show silPhaseLabel;
import '../store.dart';
import '../theme.dart';
import '../widgets/obs_row.dart';
import '../widgets/overlay_page.dart' show ContentWidth;
import '../widgets/sil_mark.dart';

// ---------------------------------------------------------------------------
// Years: vertical scrolling grid of mini months (like the iPhone calendar).
// ---------------------------------------------------------------------------

/// Lets the page ask the years grid to scroll to a given year.
class YearsJump extends ChangeNotifier {
  int year = 0;

  void to(int y) {
    year = y;
    notifyListeners();
  }
}

class YearsGrid extends StatefulWidget {
  const YearsGrid({
    super.key,
    required this.store,
    required this.initialYear,
    required this.jump,
    required this.onTopYear,
    required this.onPickMonth,
  });

  final AppStore store;
  final int initialYear;
  final YearsJump jump;
  final ValueChanged<int> onTopYear;
  final void Function(DateTime month, Offset globalCenter) onPickMonth;

  @override
  State<YearsGrid> createState() => YearsGridState();
}

class YearsGridState extends State<YearsGrid> {
  static const _pad = 12.0;
  static const _gap = 8.0;
  static const _vGap = 12.0;
  static const _yearTitleH = 46.0;
  static const _monthTitleH = 20.0;

  /// Widest the years grid gets: 4 columns of ~182px, so each mini month stays about square (1:1)
  /// instead of turning into a wide, short strip on big screens.
  static const maxWidth = 2 * _pad + 3 * _gap + 4 * 182.0;

  ScrollController? _c;
  double _extent = 0;
  int _lastTop = -1;

  static int get _yearCount => calendarEndYear - calendarStartYear + 1;

  /// How far the years list is scrolled, or null while it is not built yet.
  double? get scrollOffset => (_c != null && _c!.hasClients) ? _c!.offset : null;

  /// Where the day numbers (the mini grid) of [month] sit inside a years view of [size], in that
  /// view's own coordinates. [offset] is the scroll offset; null means the list is scrolled to
  /// the top of [month]'s year. The grid morph resizes exactly this rectangle into the month grid.
  static Rect miniGridRect(Size size, DateTime month, double? offset) {
    final w = size.width > maxWidth ? maxWidth : size.width;
    final sideX = (size.width - w) / 2;
    final cols = w >= 700 ? 4 : 3;
    final cellW = (w - 2 * _pad - (cols - 1) * _gap) / cols;
    final rowH = (cellW / 7).clamp(11.0, 26.0).toDouble();
    final monthH = _monthTitleH + 3 + 6 * rowH;
    final ext = _yearTitleH + (12 ~/ cols) * (monthH + _vGap) + 8;
    final yearTop = (month.year - calendarStartYear).clamp(0, _yearCount - 1).toInt() * ext;
    final i = month.month - 1;
    final x = sideX + _pad + (i % cols) * (cellW + _gap);
    final y = yearTop - (offset ?? yearTop) + _yearTitleH + (i ~/ cols) * (monthH + _vGap) + _monthTitleH + 3;
    return Rect.fromLTWH(x, y, cellW, 6 * rowH);
  }

  @override
  void initState() {
    super.initState();
    widget.jump.addListener(_onJump);
  }

  @override
  void dispose() {
    widget.jump.removeListener(_onJump);
    _c?.dispose();
    super.dispose();
  }

  int _colsFor(double w) => w >= 700 ? 4 : 3;

  double _cellW(double w, int cols) => (w - 2 * _pad - (cols - 1) * _gap) / cols;

  double _rowH(double cellW) => (cellW / 7).clamp(11.0, 26.0);

  double _extentFor(double w) {
    final cols = _colsFor(w);
    final rows = 12 ~/ cols;
    final monthH = _monthTitleH + 3 + 6 * _rowH(_cellW(w, cols));
    return _yearTitleH + rows * (monthH + _vGap) + 8;
  }

  int _yearAtOffset(double offset) {
    if (_extent <= 0) return widget.initialYear;
    final i = ((offset + _extent * 0.35) / _extent).floor().clamp(0, _yearCount - 1);
    return calendarStartYear + i;
  }

  void _onScroll() {
    final c = _c;
    if (c == null || !c.hasClients) return;
    final y = _yearAtOffset(c.offset);
    if (y == _lastTop) return;
    _lastTop = y;
    widget.onTopYear(y);
  }

  double _offsetOf(int year) => ((year - calendarStartYear).clamp(0, _yearCount - 1)) * _extent;

  void _onJump() {
    final c = _c;
    if (c == null || !c.hasClients) return;
    final target = _offsetOf(widget.jump.year).clamp(0.0, c.position.maxScrollExtent);
    c.animateTo(target, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth <= 0) return const SizedBox.shrink();
        final w = box.maxWidth > maxWidth ? maxWidth : box.maxWidth;
        final sideX = (box.maxWidth - w) / 2;
        final ext = _extentFor(w);
        if (_c == null) {
          _extent = ext;
          _c = ScrollController(initialScrollOffset: _offsetOf(widget.initialYear))..addListener(_onScroll);
        } else if ((ext - _extent).abs() > 0.5) {
          final keep = _yearAtOffset(_c!.hasClients ? _c!.offset : 0);
          _extent = ext;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final c = _c;
            if (!mounted || c == null || !c.hasClients) return;
            c.jumpTo(_offsetOf(keep).clamp(0.0, c.position.maxScrollExtent));
          });
        }
        final cols = _colsFor(w);
        final cellW = _cellW(w, cols);
        final store = widget.store;
        final lang = store.lang;
        final today = DateTime.now();
        return ListView.builder(
          controller: _c,
          padding: EdgeInsets.symmetric(horizontal: sideX),
          itemExtent: ext,
          itemCount: _yearCount,
          itemBuilder: (context, i) {
            final year = calendarStartYear + i;
            return _YearBlock(
              year: year,
              cols: cols,
              cellW: cellW,
              rowH: _rowH(cellW),
              lang: lang,
              weekStartsOn: store.weekStartsOn,
              today: today,
              onPickMonth: widget.onPickMonth,
            );
          },
        );
      },
    );
  }
}

class _YearBlock extends StatelessWidget {
  const _YearBlock({
    required this.year,
    required this.cols,
    required this.cellW,
    required this.rowH,
    required this.lang,
    required this.weekStartsOn,
    required this.today,
    required this.onPickMonth,
  });

  final int year;
  final int cols;
  final double cellW;
  final double rowH;
  final Lang lang;
  final int weekStartsOn;
  final DateTime today;
  final void Function(DateTime month, Offset globalCenter) onPickMonth;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final red = dayToneColor(context, 'sunday');
    final isThisYear = today.year == year;
    final rows = 12 ~/ cols;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: YearsGridState._pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: YearsGridState._yearTitleH,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 2, top: 6),
                child: Text(
                  lang == Lang.en ? '$year' : khmerNum(year),
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isThisYear ? red : cs.onSurface,
                      ),
                ),
              ),
            ),
          ),
          for (var r = 0; r < rows; r++) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < cols; c++) ...[
                  if (c > 0) const SizedBox(width: YearsGridState._gap),
                  SizedBox(
                    width: cellW,
                    child: _MiniMonth(
                      month: DateTime(year, r * cols + c + 1, 1),
                      rowH: rowH,
                      lang: lang,
                      weekStartsOn: weekStartsOn,
                      today: today,
                      onTap: onPickMonth,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: YearsGridState._vGap),
          ],
        ],
      ),
    );
  }
}

final _monthMarkCache = <int, ({Set<int> publicDays, Set<int> holidayDays})>{};

({Set<int> publicDays, Set<int> holidayDays}) _monthHolidayMarks(DateTime month) {
  return _monthMarkCache[month.year * 12 + month.month - 1] ??= () {
    final pub = <int>{};
    final hol = <int>{};
    for (var d = 1; d <= daysInMonth(month); d++) {
      final iso = isoOf(DateTime(month.year, month.month, d));
      if (isPublicHoliday(iso)) {
        pub.add(d);
      } else if (isObservanceHoliday(iso)) {
        hol.add(d);
      }
    }
    return (publicDays: pub, holidayDays: hol);
  }();
}

class _MiniMonth extends StatelessWidget {
  const _MiniMonth({
    required this.month,
    required this.rowH,
    required this.lang,
    required this.weekStartsOn,
    required this.today,
    required this.onTap,
  });

  final DateTime month;
  final double rowH;
  final Lang lang;
  final int weekStartsOn;
  final DateTime today;
  final void Function(DateTime month, Offset globalCenter) onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final red = dayToneColor(context, 'sunday');
    final isThisMonth = today.year == month.year && today.month == month.month;
    final firstOffset = (((DateTime(month.year, month.month, 1).weekday % 7) - weekStartsOn) + 7) % 7;
    final dayCount = daysInMonth(month);
    final marks = _monthHolidayMarks(month);
    final publicDays = marks.publicDays;
    final holidayDays = marks.holidayDays;
    final holidayColor = dayToneColor(context, 'holiday');
    final todayTone = isThisMonth
        ? (publicDays.contains(today.day) ? 'sunday' : holidayDays.contains(today.day) ? 'holiday' : 'default')
        : 'default';
    final todayStyle = todayColors(context, todayTone);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        final box = context.findRenderObject();
        final center = box is RenderBox && box.hasSize
            ? box.localToGlobal(box.size.center(Offset.zero))
            : Offset.zero;
        onTap(month, center);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: YearsGridState._monthTitleH,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Text(
                  monthsOf(lang)[month.month - 1],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isThisMonth ? red : cs.onSurface,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 3),
          // One painter per month instead of ~42 Containers/Texts: far fewer widgets to build,
          // lay out and paint while scrolling the years grid.
          RepaintBoundary(
            child: CustomPaint(
              size: Size(double.infinity, rowH * 6),
              painter: _MiniGridPainter(
                firstOffset: firstOffset,
                days: dayCount,
                publicDays: publicDays,
                holidayDays: holidayDays,
                holidayColor: holidayColor,
                rowH: rowH,
                fontSize: (rowH * 0.62).clamp(8.0, 13.0),
                sunAt: sundayIndex(weekStartsOn),
                todayDay: isThisMonth ? today.day : -1,
                normal: cs.onSurface,
                red: red,
                fill: todayStyle.fill,
                onFill: todayStyle.onFill,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniGridPainter extends CustomPainter {
  const _MiniGridPainter({
    required this.firstOffset,
    required this.days,
    required this.publicDays,
    required this.holidayDays,
    required this.holidayColor,
    required this.rowH,
    required this.fontSize,
    required this.sunAt,
    required this.todayDay,
    required this.normal,
    required this.red,
    required this.fill,
    required this.onFill,
  });

  final int firstOffset;
  final int days;
  final Set<int> publicDays;
  final Set<int> holidayDays;
  final Color holidayColor;
  final double rowH;
  final double fontSize;
  final int sunAt;
  final int todayDay;
  final Color normal;
  final Color red;
  final Color fill;
  final Color onFill;

  // Day numbers repeat in every month, so each (number, colour, size, weight) is laid out once.
  static final _cache = <(int, int, double, bool), TextPainter>{};

  static TextPainter _label(int n, Color color, double size, bool bold) {
    if (_cache.length > 600) _cache.clear();
    return _cache[(n, color.toARGB32(), size, bold)] ??= TextPainter(
      text: TextSpan(
        text: '$n',
        style: TextStyle(
          fontSize: size,
          height: 1.0,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final colW = size.width / 7;
    final circle = Paint()..color = fill;
    for (var d = 1; d <= days; d++) {
      final idx = firstOffset + d - 1;
      final c = idx % 7;
      final center = Offset((c + 0.5) * colW, (idx ~/ 7 + 0.5) * rowH);
      final isToday = d == todayDay;
      if (isToday) canvas.drawCircle(center, rowH / 2, circle);
      final color = isToday
          ? onFill
          : publicDays.contains(d) || c == sunAt
              ? red
              : holidayDays.contains(d)
                  ? holidayColor
                  : normal;
      final tp = _label(d, color, fontSize, isToday);
      tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _MiniGridPainter o) =>
      o.firstOffset != firstOffset ||
      o.days != days ||
      !setEquals(o.publicDays, publicDays) ||
      !setEquals(o.holidayDays, holidayDays) ||
      o.holidayColor != holidayColor ||
      o.rowH != rowH ||
      o.fontSize != fontSize ||
      o.sunAt != sunAt ||
      o.todayDay != todayDay ||
      o.normal != normal ||
      o.red != red ||
      o.fill != fill ||
      o.onFill != onFill;
}

// ---------------------------------------------------------------------------
// Weeks: one vertical scroll of weeks, one row per day with its holidays and tasks.
// ---------------------------------------------------------------------------

DateTime weekStartOf(DateTime d, int weekStartsOn) {
  final off = ((d.weekday % 7) - weekStartsOn + 7) % 7;
  return addDays(DateTime(d.year, d.month, d.day), -off);
}

DateTime _weekEpoch(int ws) => weekStartOf(DateTime(calendarStartYear, 1, 1), ws);

int weekIndexOf(DateTime d, int ws) {
  final e = _weekEpoch(ws);
  final a = DateTime.utc(e.year, e.month, e.day);
  final b = DateTime.utc(d.year, d.month, d.day);
  return b.difference(a).inDays ~/ 7;
}

DateTime weekFromIndex(int i, int ws) => addDays(_weekEpoch(ws), i * 7);

int weekCount(int ws) {
  final e = _weekEpoch(ws);
  final a = DateTime.utc(e.year, e.month, e.day);
  final b = DateTime.utc(calendarEndYear, 12, 31);
  return b.difference(a).inDays ~/ 7 + 1;
}

/// Weeks: one continuous vertical scroll. Every week block has a fixed height so the
/// scroll offset <-> week index maths stays O(1) over the whole calendar range.
const double weekHeadH = 36;
const double weekDayH = 112;
const double weekBlockH = weekHeadH + 7 * weekDayH;

class WeekPager extends StatefulWidget {
  const WeekPager({super.key, required this.store, required this.onOpenObs, required this.onOpenDay});

  final AppStore store;
  final ValueChanged<Observance> onOpenObs;
  final ValueChanged<DateTime> onOpenDay;

  @override
  State<WeekPager> createState() => _WeekPagerState();
}

class _WeekPagerState extends State<WeekPager> {
  late ScrollController _c;
  late int _ws;
  late int _reported; // week index the store cursor currently points at because of us

  AppStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _ws = store.weekStartsOn;
    _reported = _cursorWeek();
    _c = ScrollController(initialScrollOffset: _reported * weekBlockH)..addListener(_onScroll);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  int _cursorWeek() => weekIndexOf(fromIso(store.cursor), _ws).clamp(0, weekCount(_ws) - 1);

  void _onScroll() {
    if (!_c.hasClients) return;
    final top = ((_c.offset + weekBlockH * 0.3) / weekBlockH).floor().clamp(0, weekCount(_ws) - 1);
    if (top == _reported) return;
    _reported = top;
    final cur = fromIso(store.cursor);
    final dayOffset = ((cur.weekday % 7) - _ws + 7) % 7;
    store.setCursor(isoOf(addDays(weekFromIndex(top, _ws), dayOffset)));
  }

  void _jumpTo(int week) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_c.hasClients) return;
      _c.jumpTo((week * weekBlockH).clamp(0.0, _c.position.maxScrollExtent));
    });
  }

  @override
  Widget build(BuildContext context) {
    // The week start setting changed: the index space moved, so re-anchor on the cursor.
    if (_ws != store.weekStartsOn) {
      _ws = store.weekStartsOn;
      _reported = _cursorWeek();
      _jumpTo(_reported);
    } else {
      // The cursor moved for another reason (Today button, date picker): follow it.
      final want = _cursorWeek();
      if (want != _reported) {
        _reported = want;
        _jumpTo(want);
      }
    }
    final ws = _ws;
    return ListView.builder(
      controller: _c,
      itemExtent: weekBlockH,
      itemCount: weekCount(ws),
      itemBuilder: (context, i) => _WeekPage(
        start: weekFromIndex(i, ws),
        store: store,
        onOpenObs: widget.onOpenObs,
        onOpenDay: widget.onOpenDay,
      ),
    );
  }
}

String _weekRange(DateTime a, DateTime b, Lang lang) {
  final m = monthsOf(lang);
  String n(int v) => lang == Lang.en ? '$v' : khmerNum(v);
  if (a.year != b.year) return '${n(a.day)} ${m[a.month - 1]} ${n(a.year)} – ${n(b.day)} ${m[b.month - 1]} ${n(b.year)}';
  if (a.month != b.month) return '${n(a.day)} ${m[a.month - 1]} – ${n(b.day)} ${m[b.month - 1]} ${n(b.year)}';
  return '${n(a.day)} – ${n(b.day)} ${m[a.month - 1]} ${n(b.year)}';
}

/// Observances for the 7 days from [start], taken from the per-month cache instead of
/// recomputing a range every time a week page rebuilds while swiping.
List<Observance> weekObservances(DateTime start, List<CalendarEvent> events) {
  final end = addDays(start, 6);
  final lo = isoOf(start);
  final hi = isoOf(end);
  final out = <Observance>[];
  void take(DateTime month) {
    for (final o in monthObservances(month, events)) {
      if (o.kind == Kind.sil) continue;
      if (o.date.compareTo(lo) >= 0 && o.date.compareTo(hi) <= 0) out.add(o);
    }
  }

  take(start);
  if (!sameMonth(start, end)) take(end);
  return out;
}

/// The range line ("5 - 11 Dec 2026") on top of a week.
class WeekHead extends StatelessWidget {
  const WeekHead({super.key, required this.start, required this.lang, required this.isThisWeek});

  final DateTime start;
  final Lang lang;
  final bool isThisWeek;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: weekHeadH,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 6, top: 8),
          child: Text(
            _weekRange(start, addDays(start, 6), lang),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: isThisWeek ? dayToneColor(context, 'sunday') : cs.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// The 7 day rows of the week starting [start], each [weekDayH] high, as the weeks view draws them.
List<Widget> buildWeekDayRows(AppStore store, DateTime start, ValueChanged<Observance> onOpenObs, ValueChanged<DateTime> onOpenDay) {
  final heads = weekdaysStarting(store.lang, store.weekStartsOn);
  var items = <Observance>[];
  try {
    items = weekObservances(start, store.events);
  } catch (_) {}
  final byDay = <String, List<Observance>>{};
  for (final o in items) {
    byDay.putIfAbsent(o.date, () => []).add(o);
  }
  return [
    for (var i = 0; i < 7; i++)
      WeekDayRow(
        day: addDays(start, i),
        weekdayLabel: heads[i],
        items: byDay[isoOf(addDays(start, i))] ?? const [],
        minHeight: weekDayH - 6,
        store: store,
        onOpenObs: onOpenObs,
        onOpenDay: onOpenDay,
      ),
  ];
}

class _WeekPage extends StatelessWidget {
  const _WeekPage({required this.start, required this.store, required this.onOpenObs, required this.onOpenDay});

  final DateTime start;
  final AppStore store;
  final ValueChanged<Observance> onOpenObs;
  final ValueChanged<DateTime> onOpenDay;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lang = store.lang;
    final heads = weekdaysStarting(lang, store.weekStartsOn);
    var items = <Observance>[];
    try {
      items = weekObservances(start, store.events);
    } catch (_) {}
    final byDay = <String, List<Observance>>{};
    for (final o in items) {
      byDay.putIfAbsent(o.date, () => []).add(o);
    }
    final isThisWeek = weekStartOf(DateTime.now(), store.weekStartsOn) == start;
    return ContentWidth(
      child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
      child: Column(
        children: [
          WeekHead(start: start, lang: lang, isThisWeek: isThisWeek),
          for (var i = 0; i < 7; i++)
            SizedBox(
              height: weekDayH,
              child: WeekDayRow(
                day: addDays(start, i),
                weekdayLabel: heads[i],
                items: byDay[isoOf(addDays(start, i))] ?? const [],
                minHeight: weekDayH - 6,
                store: store,
                onOpenObs: onOpenObs,
                onOpenDay: onOpenDay,
              ),
            ),
        ],
      ),
      ),
    );
  }
}

class WeekDayRow extends StatelessWidget {
  const WeekDayRow({
    required this.day,
    required this.weekdayLabel,
    required this.items,
    required this.minHeight,
    required this.store,
    required this.onOpenObs,
    required this.onOpenDay,
  });

  final DateTime day;
  final String weekdayLabel;
  final List<Observance> items;
  final double minHeight;
  final AppStore store;
  final ValueChanged<Observance> onOpenObs;
  final ValueChanged<DateTime> onOpenDay;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lang = store.lang;
    final iso = isoOf(day);
    final isToday = iso == todayIso();
    final selected = iso == store.selected;
    final lunar = lunarOf(day);
    final toneId = dayTone(iso, true);
    final tone = dayToneColor(context, toneId);
    final todayStyle = isToday ? todayColors(context, toneId) : null;
    final lunarText = lang == Lang.en
        ? '${silPhaseLabel(lunar, lang)} · ${monthEn[lunar.khmerMonth] ?? lunar.khmerMonth}'
        : '${silPhaseLabel(lunar, lang)} ខែ${lunar.khmerMonth}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: selected ? cs.primaryContainer.withValues(alpha: 0.35) : cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onOpenDay(day),
          child: Container(
            height: minHeight,
            padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: selected && !isToday ? Border.all(color: cs.primary, width: 1.5) : null,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 56,
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          weekdayLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: todayStyle != null ? BoxDecoration(color: todayStyle.fill, shape: BoxShape.circle) : null,
                        child: Text(
                          '${day.day}',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: todayStyle?.onFill ?? tone,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              lunarText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                            ),
                          ),
                          if (lunar.isSilDay) const SilMark(size: 14),
                        ],
                      ),
                      for (final o in items.length <= 2 ? items : items.take(1))
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: SizedBox(
                            height: 26,
                            child: _ObsChip(item: o, lang: lang, onTap: () => onOpenObs(o)),
                          ),
                        ),
                      if (items.length > 2)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: SizedBox(
                            height: 26,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                lang == Lang.en ? '+${items.length - 1} more' : '+${khmerNum(items.length - 1)} ផ្សេងទៀត',
                                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ObsChip extends StatelessWidget {
  const _ObsChip({required this.item, required this.lang, required this.onTap});

  final Observance item;
  final Lang lang;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = dayToneColor(context, colorKind(item));
    return Material(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              Container(width: 3, height: 14, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  obsTitle(item, lang),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: color, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Day: days in one vertical scroll, each with its hours and minutes. The most zoomed-in grid.
// ---------------------------------------------------------------------------

/// A timed task placed on the day's time line.
class _Slot {
  _Slot(this.event, this.obs, this.start, this.end);

  final CalendarEvent event;
  final Observance? obs;
  final int start; // minutes since midnight
  final int end;
  int col = 0;
  int cols = 1;
}

int? _minutesOf(String? hhmm) {
  if (hhmm == null) return null;
  final p = hhmm.split(':');
  if (p.length < 2) return null;
  final h = int.tryParse(p[0]);
  final m = int.tryParse(p[1]);
  if (h == null || m == null) return null;
  return h * 60 + m;
}

String _hhmm(int minutes) {
  final m = minutes.clamp(0, 1439).toInt();
  return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

/// Days are one continuous vertical scroll: scroll down for the next day, up for the previous
/// one. Every day is a block of the same height (its header, its all day items and its 24 hours),
/// so the scroll offset <-> day maths stays O(1) over the whole calendar range, like the weeks.
class DayView extends StatefulWidget {
  const DayView({super.key, required this.store, required this.onOpenObs, required this.onOpenDay});

  final AppStore store;
  final ValueChanged<Observance> onOpenObs;
  final ValueChanged<DateTime> onOpenDay;

  @override
  State<DayView> createState() => _DayViewState();
}

class _DayViewState extends State<DayView> {
  static const _hourH = 60.0;
  static const _labelW = 58.0;
  static const _topPad = 10.0;
  static const _headH = 72.0;
  static const _allDayH = 30.0;
  static const _lineH = 24 * _hourH + _topPad * 2;
  static const _blockH = _headH + _allDayH + _lineH;

  static final _epoch = DateTime.utc(calendarStartYear, 1, 1);
  static final _count = DateTime.utc(calendarEndYear, 12, 31).difference(_epoch).inDays + 1;

  late final ScrollController _c;
  late int _reported; // day index the store cursor currently points at because of us
  Timer? _tick;

  AppStore get store => widget.store;

  static int _indexOf(DateTime d) => DateTime.utc(d.year, d.month, d.day).difference(_epoch).inDays;

  static DateTime _dayAt(int i) => addDays(DateTime(calendarStartYear, 1, 1), i);

  int _cursorIndex() => _indexOf(fromIso(store.cursor)).clamp(0, _count - 1).toInt();

  int _stickyIndex = 0;
  /// Scroll-linked Y of the sticky head (0 = pinned, negative = pushed/hidden). No animated controllers.
  double _stickyY = 0;
  static const double _stickyH = _headH + _allDayH;

  @override
  void initState() {
    super.initState();
    _reported = _cursorIndex();
    _stickyIndex = _reported;
    _c = ScrollController(initialScrollOffset: _offsetFor(_reported))..addListener(_onScroll);
    // Keeps the "now" line on the right minute.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    // Open / rebuild may already be scrolled into the day hours — show sticky immediately.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncStickyFromOffset();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _c.dispose();
    super.dispose();
  }

  /// Where to scroll to show day [i]: its start, moved down to the hour that matters (now on
  /// today, else the first timed task, else 8:00) when that hour is far down.
  double _offsetFor(int i) {
    final day = _dayAt(i);
    final iso = isoOf(day);
    int focus;
    if (iso == todayIso()) {
      final now = DateTime.now();
      focus = now.hour * 60 + now.minute;
    } else {
      final slots = _dayData(day).slots;
      focus = slots.isEmpty ? 8 * 60 : slots.first.start;
    }
    final inside = ((focus / 60) - 1.5) * _hourH + _topPad;
    return i * _blockH + (inside > 0 ? inside : 0);
  }

  /// Sticky position is driven only by scroll offset (open, jump, scroll) — no Animated* widgets.
  void _syncStickyFromOffset() {
    if (!_c.hasClients) return;
    final offset = _c.offset;
    final sticky = (offset / _blockH).floor().clamp(0, _count - 1).toInt();
    final start = sticky * _blockH;
    final next = (sticky + 1) * _blockH;
    // Pinned at 0 while this day's body is under the top; pushed up by the next day head.
    var y = 0.0;
    if (offset <= start) {
      // Day head still at or below the top — keep sticky fully above the viewport.
      y = -_stickyH;
    } else {
      // Push out when the next day approaches (classic sticky hand-off).
      final push = next - _stickyH - offset;
      y = push < 0 ? push : 0.0;
      if (y < -_stickyH) y = -_stickyH;
    }
    if (sticky != _stickyIndex || (y - _stickyY).abs() > 0.25) {
      setState(() {
        _stickyIndex = sticky;
        _stickyY = y;
      });
    }
  }

  void _onScroll() {
    if (!_c.hasClients) return;
    _syncStickyFromOffset();
    final offset = _c.offset;
    final top = ((offset + _c.position.viewportDimension * 0.35) / _blockH).floor().clamp(0, _count - 1).toInt();
    if (top == _reported) return;
    _reported = top;
    store.setCursor(isoOf(_dayAt(top)));
  }

  void _jumpTo(int i) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_c.hasClients) return;
      _c.jumpTo(_offsetFor(i).clamp(0.0, _c.position.maxScrollExtent).toDouble());
      _syncStickyFromOffset();
    });
  }

  /// All day items and timed tasks of [day].
  ({List<Observance> allDay, List<_Slot> slots}) _dayData(DateTime day) {
    final iso = isoOf(day);
    var items = <Observance>[];
    try {
      items = monthObservances(DateTime(day.year, day.month, 1), store.events)
          .where((o) => o.date == iso && o.kind != Kind.sil)
          .toList();
    } catch (_) {}
    final allDay = <Observance>[];
    final slots = <_Slot>[];
    for (final o in items) {
      CalendarEvent? ev;
      if (o.kind == Kind.event && o.eventId != null) {
        for (final e in store.events) {
          if (e.id == o.eventId) {
            ev = e;
            break;
          }
        }
      }
      final start = _minutesOf(ev?.startTime);
      if (ev != null && ev.date == iso && ev.allDay != true && start != null) {
        final endRaw = _minutesOf(ev.endTime);
        final end = (endRaw != null && endRaw > start ? endRaw : start + 60).clamp(start + 20, 1440).toInt();
        slots.add(_Slot(ev, o, start, end));
      } else {
        allDay.add(o);
      }
    }
    _layout(slots);
    return (allDay: allDay, slots: slots);
  }

  /// Side by side columns for tasks that overlap in time.
  void _layout(List<_Slot> slots) {
    slots.sort((a, b) => a.start != b.start ? a.start.compareTo(b.start) : a.end.compareTo(b.end));
    var cluster = <_Slot>[];
    var colEnds = <int>[];
    var clusterEnd = 0;
    void close() {
      for (final x in cluster) {
        x.cols = colEnds.length;
      }
      cluster = [];
      colEnds = [];
    }

    for (final x in slots) {
      if (cluster.isNotEmpty && x.start >= clusterEnd) close();
      var col = colEnds.indexWhere((e) => e <= x.start);
      if (col < 0) {
        colEnds.add(x.end);
        col = colEnds.length - 1;
      } else {
        colEnds[col] = x.end;
      }
      x.col = col;
      clusterEnd = cluster.isEmpty ? x.end : (x.end > clusterEnd ? x.end : clusterEnd);
      cluster.add(x);
    }
    close();
  }

  @override
  Widget build(BuildContext context) {
    // The cursor moved for another reason (Today button, date picker, a morph): follow it.
    final want = _cursorIndex();
    if (want != _reported) {
      _reported = want;
      _stickyIndex = want;
      _jumpTo(want);
    }
    return LayoutBuilder(
      builder: (context, box) {
        final capW = box.maxWidth > contentMaxWidth ? contentMaxWidth : box.maxWidth;
        final side = (box.maxWidth - capW) / 2;
        return Stack(
        children: [
          ListView.builder(
            controller: _c,
            padding: EdgeInsets.symmetric(horizontal: side),
            itemExtent: _blockH,
            itemCount: _count,
            itemBuilder: (context, i) => _block(context, i, capW),
          ),
          Positioned(
            top: 0,
            left: side,
            right: side,
            child: IgnorePointer(
              ignoring: _stickyY <= -_stickyH + 0.5,
              child: Transform.translate(
                offset: Offset(0, _stickyY),
                child: Material(
                  elevation: _stickyY > -_stickyH + 0.5 ? 3 : 0,
                  color: Theme.of(context).colorScheme.surface,
                  // Same UI as the day header inside the list (not a remake).
                  child: _dayHead(context, _stickyIndex),
                ),
              ),
            ),
          ),
        ],
      );
      },
    );
  }

  /// Day header + all-day row — shared by list blocks and the sticky overlay.
  /// Tapping anywhere on the head opens the Day tab for that date.
  Widget _dayHead(BuildContext context, int i) {
    final cs = Theme.of(context).colorScheme;
    final lang = store.lang;
    final day = _dayAt(i);
    final iso = isoOf(day);
    final lunar = lunarOf(day);
    final toneId = dayTone(iso, true);
    final tone = dayToneColor(context, toneId);
    final isToday = iso == todayIso();
    final todayStyle = isToday ? todayColors(context, toneId) : null;
    final data = _dayData(day);
    final allDay = data.allDay;
    final slots = data.slots;
    final lunarText = lang == Lang.en ? lunarLabel(iso, lang) : lunar.lunarDateText;
    final gregText = lang == Lang.en ? gregorianLabel(day, lang) : lunar.gregorianDateText;
    final line = cs.outlineVariant;
    final more = allDay.length - 2;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => widget.onOpenDay(day),
        child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 1, thickness: 1, color: line),
        SizedBox(
          height: _headH - 1,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: todayStyle != null ? BoxDecoration(color: todayStyle.fill, shape: BoxShape.circle) : null,
                  child: Text(
                    '${day.day}',
                    style: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, color: todayStyle?.onFill ?? tone),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(weekdaysFull(lang)[day.weekday % 7], style: Theme.of(context).textTheme.titleMedium),
                      Text(gregText, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                      Text(lunarText, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
                if (lunar.isSilDay) const SilMark(size: 20),
              ],
            ),
          ),
        ),
        SizedBox(
          height: _allDayH,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: allDay.isEmpty
                ? (slots.isEmpty
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: Text(t(lang, 'noEventsDay'), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
                      )
                    : const SizedBox.shrink())
                : Row(
                    children: [
                      for (var k = 0; k < allDay.length && k < 2; k++) ...[
                        if (k > 0) const SizedBox(width: 6),
                        Flexible(child: _ObsChip(item: allDay[k], lang: lang, onTap: () => widget.onOpenObs(allDay[k]))),
                      ],
                      if (more > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text(
                            lang == Lang.en ? '+$more' : '+${khmerNum(more)}',
                            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
        ),
      ),
    );
  }

  Widget _block(BuildContext context, int i, double width) {
    final cs = Theme.of(context).colorScheme;
    final lang = store.lang;
    final day = _dayAt(i);
    final iso = isoOf(day);
    final isToday = iso == todayIso();
    final data = _dayData(day);
    final slots = data.slots;
    final line = cs.outlineVariant;
    final red = dayToneColor(context, 'sunday');
    final timeStyle = TextStyle(fontSize: 11, color: cs.onSurfaceVariant, fontFeatures: const [FontFeature.tabularFigures()]);
    final laneX = _labelW + 8;
    final laneW = width - laneX - 8;
    final now = DateTime.now();
    final nowMin = now.hour * 60 + now.minute;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _dayHead(context, i),
        SizedBox(
          height: _lineH,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var h = 0; h < 24; h++) ...[
                Positioned(
                  left: 0,
                  top: _topPad + h * _hourH - 7,
                  width: _labelW,
                  height: 14,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(h == 0 ? '' : formatTime12(_hhmm(h * 60)), style: timeStyle),
                  ),
                ),
                Positioned(left: laneX - 4, right: 0, top: _topPad + h * _hourH, height: 1, child: ColoredBox(color: line)),
                Positioned(
                  left: laneX + 12,
                  right: 0,
                  top: _topPad + h * _hourH + _hourH / 2,
                  height: 1,
                  child: ColoredBox(color: line.withValues(alpha: 0.4)),
                ),
              ],
              for (final x in slots)
                Positioned(
                  left: laneX + laneW / x.cols * x.col,
                  top: _topPad + x.start / 60 * _hourH + 1,
                  width: laneW / x.cols,
                  height: ((x.end - x.start) / 60 * _hourH - 2).clamp(22.0, 24 * _hourH).toDouble(),
                  child: _DaySlotBlock(slot: x, lang: lang, onOpenObs: widget.onOpenObs),
                ),
              if (isToday)
                Positioned(
                  left: 0,
                  right: 0,
                  top: _topPad + nowMin / 60 * _hourH - 7,
                  height: 14,
                  child: Row(
                    children: [
                      SizedBox(
                        width: _labelW,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            formatTime12(_hhmm(nowMin)),
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: red),
                          ),
                        ),
                      ),
                      Container(width: 8, height: 8, margin: const EdgeInsets.only(left: 4), decoration: BoxDecoration(color: red, shape: BoxShape.circle)),
                      Expanded(child: Container(height: 1.5, color: red)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DaySlotBlock extends StatelessWidget {
  const _DaySlotBlock({required this.slot, required this.lang, required this.onOpenObs});

  final _Slot slot;
  final Lang lang;
  final ValueChanged<Observance> onOpenObs;

  @override
  Widget build(BuildContext context) {
    final obs = slot.obs;
    final color = dayToneColor(context, obs == null ? 'default' : colorKind(obs));
    final ev = slot.event;
    final end = ev.endTime;
    final range = end == null || end.isEmpty ? formatTime12(_hhmm(slot.start)) : '${formatTime12(_hhmm(slot.start))} – ${formatTime12(_hhmm(slot.end))}';
    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: Material(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: obs == null ? null : () => onOpenObs(obs),
          child: Row(
            children: [
              Container(width: 3, color: color),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: LayoutBuilder(
                    builder: (context, box) => Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ev.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: color,
                            decoration: ev.done == true ? TextDecoration.lineThrough : null,
                          ),
                        ),
                        if (box.maxHeight >= 38)
                          Text(range, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: color)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
