import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../calendar/chhankitek.dart';
import '../calendar/observances.dart';
import '../dates.dart';
import '../haptics.dart';
import '../i18n.dart';
import '../store.dart';
import '../widgets/stroke_text.dart';
import '../theme.dart';
import '../widgets/carousel_slider.dart';
import '../widgets/holiday_info.dart';
import '../widgets/obs_row.dart';
import '../widgets/overlay_page.dart';
import '../widgets/pinch_zoom.dart';
import '../widgets/sil_mark.dart';
import '../widgets/task_sheet.dart';
import '../widgets/wheel_picker.dart';
import '../widgets/zoom_switcher.dart';
import 'calendar_views.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key, required this.store});
  final AppStore store;

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> with SingleTickerProviderStateMixin {
  /// Fixed heights of the parts above the month grid, so the morph knows where the grid sits.
  static const _lunarH = 40.0;
  static const _wdH = 24.0;
  static const _gridTop = _lunarH + _wdH + 4;

  final _yearsJump = YearsJump();
  late final ValueNotifier<int> _topYear = ValueNotifier<int>(fromIso(widget.store.cursor).year);
  final _yearsKey = GlobalKey<YearsGridState>();
  String _returnView = 'month';
  String _lastView = '';
  final _zoom = ZoomController();

  /// After a switch into a month grid the details of its cells (lunar day, month, dots, chips)
  /// grow in from nothing instead of popping in.
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
    value: 1,
  );
  bool _revealPending = false;

  AppStore get store => widget.store;

  @override
  void dispose() {
    _reveal.dispose();
    _yearsJump.dispose();
    _topYear.dispose();
    super.dispose();
  }

  void _setView(String v, {Offset? focal}) {
    if (v == store.calView) return;
    if (v == 'years') {
      _returnView = store.calView == 'monthFull' ? 'monthFull' : 'month';
      _topYear.value = fromIso(store.cursor).year;
    }
    Haptics.instance.tick();
    store.setCalView(v);
  }

  void _pickMonth(DateTime m, Offset focal) {
    final now = DateTime.now();
    final cur = fromIso(store.cursor);
    final day = (m.year == now.year && m.month == now.month) ? now.day : cur.day.clamp(1, daysInMonth(m));
    store.setCursor(isoOf(DateTime(m.year, m.month, day)));
    Haptics.instance.tick();
    store.setCalView(_returnView);
  }

  void _openObs(Observance item) {
    store.goToDate(item.date);
    if (item.kind == Kind.event && item.eventId != null) {
      final ev = store.events.where((e) => e.id == item.eventId).firstOrNull;
      if (ev != null) showTaskSheet(context, store: store, editing: ev);
      return;
    }
    showHolidayInfo(context, store, item);
  }

  @override
  Widget build(BuildContext context) {
    return WatchStore(
      store: widget.store,
      builder: (context, store) {
        final lang = store.lang;
        final cursor = fromIso(store.cursor);
        final today = todayIso();
        final view = store.calView;

        if (view != _lastView) {
          if (_lastView.isNotEmpty && (view == 'month' || view == 'monthFull')) {
            _revealPending = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _revealPending = false;
              _reveal.forward(from: 0);
            });
          }
          _lastView = view;
        }

        final viewIndex = calViewIds.indexOf(view);
        String? peekKey(int steps) {
          final j = viewIndex + steps;
          if (j < 0 || j >= calViewIds.length) return null;
          return calViewIds[j];
        }

        return PinchZoom(
          onStart: _zoom.start,
          onUpdate: _zoom.update,
          onEnd: _zoom.end,
          child: Column(
            children: [
              _header(lang, cursor, today, view),
              Expanded(
                child: ZoomSwitcher(
                  viewKey: view,
                  index: viewIndex,
                  controller: _zoom,
                  peek: peekKey,
                  levelsOut: viewIndex,
                  levelsIn: calViewIds.length - 1 - viewIndex,
                  onCommit: _setView,
                  onLimit: Haptics.instance.thud,
                  morph: _morphFrame,
                  child: AnimatedBuilder(
                    animation: _reveal,
                    builder: (context, _) => _bodyFor(view, _revealPending ? 0.0 : _reveal.value),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ---- the views at rest --------------------------------------------------

  Widget _bodyFor(String v, double reveal) {
    final cursor = fromIso(store.cursor);
    return switch (v) {
      'years' => YearsGrid(
          key: _yearsKey,
          store: store,
          initialYear: cursor.year,
          jump: _yearsJump,
          onTopYear: (y) => _topYear.value = y,
          onPickMonth: _pickMonth,
        ),
      'week' => WeekPager(store: store, onOpenObs: _openObs),
      'day' => DayView(store: store, onOpenObs: _openObs),
      _ => _monthBody(v, reveal),
    };
  }

  Widget _sideWidget() {
    final cursor = fromIso(store.cursor);
    final items = monthObservances(cursor, store.events).where((i) => i.kind != Kind.sil).toList();
    final holidays = items.where((i) => i.kind != Kind.event).toList();
    final tasks = items.where((i) => i.kind == Kind.event).toList();
    return _sideList(store.lang, holidays, tasks, store.selected);
  }

  Widget _monthBody(String v, double reveal) {
    final cursor = fromIso(store.cursor);
    final wide = MediaQuery.sizeOf(context).width >= wideBreak && v == 'month';
    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _monthBlock(cursor, fill: true, full: false, reveal: reveal)),
          VerticalDivider(width: 1, color: Theme.of(context).colorScheme.outlineVariant),
          SizedBox(
            width: MediaQuery.sizeOf(context).width >= xlBreak ? 400 : 360,
            child: SingleChildScrollView(child: _sideWidget()),
          ),
        ],
      );
    }
    if (v == 'monthFull') return _monthBlock(cursor, fill: true, full: true, reveal: reveal);
    return ListView(
      children: [
        _monthBlock(cursor, fill: false, full: false, reveal: reveal),
        _sideWidget(),
      ],
    );
  }

  // ---- the morph between two neighbouring views ---------------------------
  //
  // Every frame is made of what is already on screen: the grid resizes into the next grid, the
  // parts that are new grow in from the edge they belong to and the parts that go away slide
  // off it. Nothing is cross-faded. [t] is 0 for the more zoomed-out view, 1 for the next one.

  static double _smooth(double x) => Curves.easeInOutCubic.transform(x.clamp(0.0, 1.0).toDouble());

  Widget _morphFrame(BuildContext context, Size s, int lower, double t) {
    if (t <= 0) return _bodyFor(calViewIds[lower], 1);
    if (t >= 1) return _bodyFor(calViewIds[lower + 1], 1);
    final pair = '${calViewIds[lower]}>${calViewIds[lower + 1]}';
    final frame = switch (pair) {
      'years>month' => _yearsMonthMorph(context, s, t),
      'month>monthFull' => _monthMorph(s, t),
      'monthFull>week' => _fullWeekMorph(context, s, t),
      'week>day' => _weekDayMorph(context, s, t),
      _ => _bodyFor(calViewIds[lower + 1], 1),
    };
    return IgnorePointer(child: frame);
  }

  ({Rect grid, double sideW, bool wide}) _monthLayout(Size s) {
    if (s.width >= wideBreak) {
      final sideW = s.width >= xlBreak ? 400.0 : 360.0;
      final bw = s.width - sideW - 1;
      return (grid: Rect.fromLTWH(8, _gridTop, bw - 16, s.height - _gridTop), sideW: sideW, wide: true);
    }
    final w = s.width - 16;
    final rowH = ((w / 7) / 0.88).clamp(44.0, 72.0).toDouble();
    return (grid: Rect.fromLTWH(8, _gridTop, w, rowH * 6), sideW: 0, wide: false);
  }

  /// Years -> month: the mini grid of the month you are on resizes into the month grid. The
  /// lunar line, weekday names and the events list slide in around it.
  Widget _yearsMonthMorph(BuildContext context, Size s, double t) {
    final cursor = fromIso(store.cursor);
    final lang = store.lang;
    final month = DateTime(cursor.year, cursor.month, 1);
    final lay = _monthLayout(s);
    final src = YearsGridState.miniGridRect(s, month, _yearsKey.currentState?.scrollOffset);
    final dst = lay.grid;
    final sx = math.pow(dst.width / src.width, t).toDouble();
    final sy = math.pow(dst.height / src.height, t).toDouble();
    final c = Offset.lerp(src.center, dst.center, t)!;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final cs = Theme.of(context).colorScheme;

    final years = Transform.translate(
      offset: c,
      child: Transform(
        alignment: Alignment.topLeft,
        transform: Matrix4.diagonal3Values(sx, sy, 1),
        child: Transform.translate(offset: Offset(-src.center.dx, -src.center.dy), child: _bodyFor('years', 1)),
      ),
    );

    final topW = lay.wide ? s.width - lay.sideW - 1 : s.width;
    final top = Positioned(
      left: 0,
      top: 0,
      width: topW,
      height: _gridTop,
      child: ClipRect(
        child: Transform.translate(
          offset: Offset(0, -(1 - t) * _gridTop),
          child: ColoredBox(
            color: bg,
            child: Column(children: [_lunarLine(cursor, lang), _weekdays(lang), const SizedBox(height: 4)]),
          ),
        ),
      ),
    );

    Widget? side;
    if (lay.wide) {
      side = Positioned(
        right: 0,
        top: 0,
        bottom: 0,
        width: lay.sideW + 1,
        child: ClipRect(
          child: Transform.translate(
            offset: Offset((1 - t) * (lay.sideW + 1), 0),
            child: ColoredBox(
              color: bg,
              child: Row(
                children: [
                  VerticalDivider(width: 1, color: cs.outlineVariant),
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const NeverScrollableScrollPhysics(),
                      child: _sideWidget(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } else if (dst.bottom < s.height - 1) {
      side = Positioned(
        left: 0,
        right: 0,
        top: dst.bottom,
        bottom: 0,
        child: ClipRect(
          child: Transform.translate(
            offset: Offset(0, (1 - t) * (s.height - dst.bottom)),
            child: ColoredBox(
              color: bg,
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: _sideWidget(),
              ),
            ),
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.hardEdge,
      children: [Positioned.fill(child: years), top, if (side != null) side],
    );
  }

  /// Month -> full-screen month: the events list slides away, the lunar line folds up and the
  /// grid grows into the space; the cells swap the month label for event chips.
  Widget _monthMorph(Size s, double f) {
    final cursor = fromIso(store.cursor);
    final lang = store.lang;
    final wide = s.width >= wideBreak;
    Widget grid() => ClipRect(child: _slide(cursor, expand: f, reveal: 1));
    if (wide) {
      final sideW = s.width >= xlBreak ? 400.0 : 360.0;
      final cs = Theme.of(context).colorScheme;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              children: [
                ClipRect(child: Align(alignment: Alignment.bottomCenter, heightFactor: 1 - f, child: _lunarLine(cursor, lang))),
                _weekdays(lang),
                Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 0), child: grid())),
              ],
            ),
          ),
          ClipRect(
            child: SizedBox(
              width: (sideW + 1) * (1 - f),
              child: OverflowBox(
                alignment: Alignment.centerLeft,
                minWidth: sideW + 1,
                maxWidth: sideW + 1,
                child: Row(
                  children: [
                    VerticalDivider(width: 1, color: cs.outlineVariant),
                    SizedBox(
                      width: sideW,
                      child: SingleChildScrollView(
                        physics: const NeverScrollableScrollPhysics(),
                        child: _sideWidget(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }
    final w = s.width - 16;
    final rowH = ((w / 7) / 0.88).clamp(44.0, 72.0).toDouble();
    final g0 = rowH * 6;
    final g1 = s.height - _wdH - 4;
    final gh = g0 + (g1 - g0) * f;
    return ClipRect(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRect(child: Align(alignment: Alignment.bottomCenter, heightFactor: 1 - f, child: _lunarLine(cursor, lang))),
            _weekdays(lang),
            Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 0), child: SizedBox(height: gh, child: grid())),
            ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: 1 - f,
                child: Transform.translate(offset: Offset(f * s.width, 0), child: _sideWidget()),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Full-screen month -> week: the row of the week you are on stretches into the 7 day rows,
  /// the other weeks slide off the top and the bottom, the weekday names leave.
  Widget _fullWeekMorph(BuildContext context, Size s, double t) {
    final cursor = fromIso(store.cursor);
    final ws = store.weekStartsOn;
    final lang = store.lang;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final month = DateTime(cursor.year, cursor.month, 1);
    final days = monthGrid(month, ws);
    var idx = days.indexWhere((d) => isoOf(d) == store.cursor);
    if (idx < 0) idx = 0;
    final star = idx ~/ 7;
    final weekStart = days[star * 7];
    final chips = monthObservances(month, store.events).where((i) => i.kind != Kind.sil).toList();
    final rows = buildWeekDayRows(store, weekStart, _openObs);
    final gy = _wdH + 4;
    final cw = (s.width - 16) / 7;
    final ch = (s.height - gy) / 6;
    final rowW = s.width - 16;
    final today = todayIso();
    final shrink = 1 - _smooth(t * 2);
    final grow = _smooth(t * 2 - 1);

    final tiles = <Widget>[];
    Widget? selected;
    for (var r = 0; r < 6; r++) {
      for (var c = 0; c < 7; c++) {
        final d = days[r * 7 + c];
        final iso = isoOf(d);
        final cell = Rect.fromLTWH(8 + c * cw, gy + r * ch, cw, ch);
        final cellWidget = SizedBox(
          width: cw,
          height: ch,
          child: _DayCell(
            day: d,
            inMonth: sameMonth(d, month),
            selected: iso == store.selected,
            isToday: iso == today,
            store: store,
            interactive: false,
            expand: 1,
            reveal: 1,
            chips: chips.where((o) => o.date == iso).take(3).toList(),
          ),
        );
        if (r == star) {
          final row = Rect.fromLTWH(8, weekHeadH + c * weekDayH, rowW, weekDayH);
          selected = Positioned.fromRect(
            rect: Rect.lerp(cell, row, t)!,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (shrink > 0.001)
                  Transform.scale(scale: shrink, child: FittedBox(fit: BoxFit.fill, child: cellWidget)),
                if (grow > 0.001)
                  Transform.scale(
                    scale: grow,
                    child: FittedBox(
                      fit: BoxFit.fill,
                      child: SizedBox(width: rowW, height: weekDayH, child: rows[c]),
                    ),
                  ),
              ],
            ),
          );
          tiles.add(selected);
        } else {
          final dy = r < star ? -t * cell.bottom : t * (s.height - cell.top);
          tiles.add(Positioned.fromRect(rect: cell.shift(Offset(0, dy)), child: cellWidget));
        }
      }
    }
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.hardEdge,
      children: [
        ...tiles,
        Positioned(left: 0, right: 0, top: -t * gy, height: _wdH, child: _weekdays(lang)),
        Positioned(
          left: 8,
          right: 8,
          top: -(1 - t) * weekHeadH,
          height: weekHeadH,
          child: ColoredBox(
            color: bg,
            child: WeekHead(start: weekStart, lang: lang, isThisWeek: weekStartOf(DateTime.now(), ws) == weekStart),
          ),
        ),
      ],
    );
  }

  /// Week -> day: the row of the day you are on grows to fill the screen, the other rows slide
  /// off, and the day's details grow in inside it.
  Widget _weekDayMorph(BuildContext context, Size s, double t) {
    final cursor = fromIso(store.cursor);
    final ws = store.weekStartsOn;
    final lang = store.lang;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final start = weekStartOf(cursor, ws);
    final rows = buildWeekDayRows(store, start, _openObs);
    final star = ((cursor.weekday % 7) - ws + 7) % 7;
    final rowW = s.width - 16;
    final full = Rect.fromLTWH(0, 0, s.width, s.height);
    final shrink = 1 - _smooth(t * 2);
    final grow = _smooth(t * 2 - 1);

    final tiles = <Widget>[];
    Widget? selected;
    for (var i = 0; i < 7; i++) {
      final row = Rect.fromLTWH(8, weekHeadH + i * weekDayH, rowW, weekDayH);
      if (i == star) {
        selected = Positioned.fromRect(
          rect: Rect.lerp(row, full, t)!,
          child: ColoredBox(
            color: bg,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (shrink > 0.001)
                  Transform.scale(
                    scale: shrink,
                    child: FittedBox(
                      fit: BoxFit.fill,
                      child: SizedBox(width: rowW, height: weekDayH, child: rows[i]),
                    ),
                  ),
                if (grow > 0.001)
                  Transform.scale(
                    scale: grow,
                    child: FittedBox(
                      fit: BoxFit.fill,
                      child: SizedBox(width: s.width, height: s.height, child: DayView(store: store, onOpenObs: _openObs)),
                    ),
                  ),
              ],
            ),
          ),
        );
      } else {
        final dy = i < star ? -t * row.bottom : t * (s.height - row.top);
        tiles.add(Positioned.fromRect(rect: row.shift(Offset(0, dy)), child: rows[i]));
      }
    }
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.hardEdge,
      children: [
        ...tiles,
        Positioned(
          left: 8,
          right: 8,
          top: -t * weekHeadH,
          height: weekHeadH,
          child: WeekHead(start: start, lang: lang, isThisWeek: weekStartOf(DateTime.now(), ws) == start),
        ),
        if (selected != null) selected,
      ],
    );
  }

  Widget _header(Lang lang, DateTime cursor, String today, String view) {
    final isYears = view == 'years';
    final now = fromIso(today);
    final titleStyle = Theme.of(context).textTheme.titleLarge;
    return ValueListenableBuilder<int>(
      valueListenable: _topYear,
      builder: (context, topYear, _) {
        final ws = store.weekStartsOn;
        final showToday = isYears
            ? topYear != now.year
            : view == 'day'
                ? store.cursor != today
                : view == 'week'
                    ? weekIndexOf(cursor, ws) != weekIndexOf(now, ws)
                    : !sameMonth(cursor, now);
        return SizedBox(
          height: 56,
          child: Row(
            children: [
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: isYears
                      ? TextButton(
                          onPressed: () async {
                            final y = await showYearWheel(
                              context,
                              lang: lang,
                              year: topYear,
                              title: lang == Lang.km ? 'ជ្រើសរើសឆ្នាំ' : 'Select year',
                            );
                            if (y == null || !mounted) return;
                            _topYear.value = y;
                            _yearsJump.to(y);
                          },
                          style: TextButton.styleFrom(
                            alignment: Alignment.centerLeft,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(lang == Lang.en ? '$topYear' : khmerNum(topYear), style: titleStyle),
                              const Icon(Icons.expand_more),
                            ],
                          ),
                        )
                      : TextButton(
                          onPressed: () => showMonthWheel(context, store: store),
                          style: TextButton.styleFrom(
                            alignment: Alignment.centerLeft,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  formatMonthTitle(cursor, lang),
                                  overflow: TextOverflow.ellipsis,
                                  style: titleStyle,
                                ),
                              ),
                              const Icon(Icons.expand_more),
                            ],
                          ),
                        ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showToday)
                    IconButton(
                      tooltip: t(lang, 'today'),
                      onPressed: () {
                        if (isYears) {
                          store.goToDate(today);
                          _yearsJump.to(now.year);
                        } else {
                          store.goToDate(today);
                        }
                      },
                      icon: const Icon(Icons.today),
                    ),
                  // Follows the pinch live: shows the level the view is nearest to, not only the
                  // one that was committed when the fingers lift.
                  ValueListenableBuilder<int?>(
                    valueListenable: _zoom.liveStep,
                    builder: (context, step, _) {
                      final i = calViewIds.indexOf(view);
                      final live = step == null || i < 0
                          ? view
                          : calViewIds[(i + step).clamp(0, calViewIds.length - 1).toInt()];
                      return _viewMenu(lang, live);
                    },
                  ),
                  IconButton(
                    tooltip: t(lang, 'addTask'),
                    onPressed: () => showTaskSheet(context, store: store, date: store.selected),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _viewMenu(Lang lang, String view) {
    const options = [
      ('years', Icons.apps, 'viewYears'),
      ('month', Icons.calendar_month, 'viewMonth'),
      ('monthFull', Icons.fullscreen, 'viewMonthFull'),
      ('week', Icons.view_week, 'viewWeek'),
      ('day', Icons.view_day, 'viewDay'),
    ];
    return PopupMenuButton<String>(
      tooltip: t(lang, 'viewGrids'),
      icon: const Icon(Icons.grid_view),
      initialValue: view,
      onSelected: _setView,
      itemBuilder: (context) => [
        for (final o in options)
          PopupMenuItem<String>(
            value: o.$1,
            child: Row(
              children: [
                Icon(o.$2, size: 20),
                const SizedBox(width: 12),
                Expanded(child: Text(t(lang, o.$3))),
                if (view == o.$1) const Icon(Icons.check, size: 18),
              ],
            ),
          ),
      ],
    );
  }

  Widget _lunarLine(DateTime cursor, Lang lang) {
    final shown = cursor.day.clamp(1, daysInMonth(cursor));
    final d = DateTime(cursor.year, cursor.month, shown);
    final lunar = lunarOf(d);
    final cs = Theme.of(context).colorScheme;
    final lunarText = lang == Lang.en ? lunarLabel(isoOf(d), lang) : lunar.lunarDateText;
    final gregText = lang == Lang.en ? gregorianLabel(d, lang) : lunar.gregorianDateText;
    return SizedBox(
      height: _lunarH,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                lunarText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12, height: 1.35),
              ),
            ),
            const SizedBox(width: 12),
            Text(gregText, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _weekdays(Lang lang) {
    final heads = weekdaysStarting(lang, store.weekStartsOn);
    final sunAt = sundayIndex(store.weekStartsOn);
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: _wdH,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            for (var i = 0; i < heads.length; i++)
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      heads[i],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: i == sunAt ? const Color(0xFFC62828) : cs.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _slide(DateTime cursor, {double expand = 0, double reveal = 1}) {
    return CarouselSlider(
      index: monthIndexOf(cursor),
      itemCount: monthCount(),
      itemBuilder: (context, i) {
        final month = monthFromIndex(i);
        return _MonthGrid(
          month: month,
          store: store,
          interactive: true,
          expand: expand,
          reveal: reveal,
        );
      },
      onIndexChanged: (i) {
        final next = monthFromIndex(i);
        final day = cursor.day.clamp(1, daysInMonth(next));
        store.setCursor(isoOf(DateTime(next.year, next.month, day)));
      },
    );
  }

  Widget _monthBlock(DateTime cursor, {required bool fill, required bool full, double reveal = 1}) {
    final lang = store.lang;
    final expand = full ? 1.0 : 0.0;
    final track = fill
        ? Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: ClipRect(clipBehavior: Clip.hardEdge, child: _slide(cursor, expand: expand, reveal: reveal)),
            ),
          )
        : Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            child: LayoutBuilder(
              builder: (ctx, box) {
                final w = box.maxWidth;
                if (w <= 0) return const SizedBox.shrink();
                final cell = w / 7;
                final rowH = (cell / 0.88).clamp(44.0, 72.0);
                return SizedBox(
                  width: w,
                  height: rowH * 6,
                  child: ClipRect(clipBehavior: Clip.hardEdge, child: _slide(cursor, expand: expand, reveal: reveal)),
                );
              },
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!full) _lunarLine(cursor, lang),
        _weekdays(lang),
        track,
      ],
    );
  }

  Widget _sideList(Lang lang, List<Observance> holidays, List<Observance> tasks, String selected) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 4),
          child: Row(
            children: [
              Expanded(child: Text(t(lang, 'events'), style: Theme.of(context).textTheme.titleMedium)),
              CountChip(
                count: holidays.length,
                onTap: () {
                  store.setLastTab(TabId.events);
                  store.setLastEventsPane('all');
                  context.go('/events');
                },
              ),
            ],
          ),
        ),
        if (holidays.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Text(t(lang, 'noHolidaysMonth'), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
          )
        else
          for (final item in holidays)
            ObsRow(
              item: item,
              lang: lang,
              active: item.date == selected,
              onTap: () => _openObs(item),
            ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 4),
          child: Row(
            children: [
              Expanded(child: Text(t(lang, 'tasks'), style: Theme.of(context).textTheme.titleMedium)),
              CountChip(
                count: tasks.length,
                onTap: () {
                  store.setLastTab(TabId.events);
                  store.setLastEventsPane('task');
                  context.go('/events');
                },
              ),
            ],
          ),
        ),
        if (tasks.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: Text(t(lang, 'noTasksMonth'), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
          )
        else
          for (final item in tasks)
            ObsRow(
              item: item,
              lang: lang,
              active: item.date == selected,
              onTap: () => _openObs(item),
            ),
      ],
    );
  }
}

/// Scale for a detail that grows in or out; never exactly 0 so the matrix stays valid.
double _grow(double v) => v.clamp(0.0001, 1.0).toDouble();

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.store,
    required this.interactive,
    required this.expand,
    required this.reveal,
  });
  final DateTime month;
  final AppStore store;
  final bool interactive;

  /// 0 = normal month, 1 = full-screen month (event chips instead of the lunar month label).
  final double expand;

  /// 0..1: how much of the cell details has grown in after a switch into this grid.
  final double reveal;

  @override
  Widget build(BuildContext context) {
    final gridDays = monthGrid(month, store.weekStartsOn);
    final today = todayIso();
    // Event chips are only drawn in the expanded layout, so don't build the
    // month's observance list at all otherwise.
    final chips = (interactive && expand >= 0.5)
        ? monthObservances(month, store.events).where((i) => i.kind != Kind.sil).toList()
        : const <Observance>[];
    final selectedIso = store.selected;

    Widget cellAt(int i) {
      final d = gridDays[i];
      final iso = isoOf(d);
      return _DayCell(
        day: d,
        inMonth: sameMonth(d, month),
        selected: iso == selectedIso,
        isToday: iso == today,
        store: store,
        interactive: interactive,
        expand: expand,
        reveal: reveal,
        chips: expand >= 0.5 ? chips.where((c) => c.date == iso).take(3).toList() : const [],
      );
    }

    return Column(
      children: [
        for (var r = 0; r < 6; r++)
          Expanded(
            child: Row(
              children: [
                for (var c = 0; c < 7; c++) Expanded(child: cellAt(r * 7 + c)),
              ],
            ),
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.selected,
    required this.isToday,
    required this.store,
    required this.interactive,
    required this.expand,
    required this.reveal,
    required this.chips,
  });
  final DateTime day;
  final bool inMonth;
  final bool selected;
  final bool isToday;
  final AppStore store;
  final bool interactive;
  final double expand;
  final double reveal;
  final List<Observance> chips;

  @override
  Widget build(BuildContext context) {
    final iso = isoOf(day);
    final tone = dayTone(iso, inMonth);
    final mark = hasDayMark(iso, store.events);
    final lunar = lunarOf(day);
    final cs = Theme.of(context).colorScheme;
    final color = dayToneColor(context, tone);
    final todayStyle = isToday ? todayColors(context, tone) : null;
    final fill = todayStyle?.fill ?? Colors.transparent;
    final onFill = todayStyle?.onFill;
    // The month label and the dot grow out as the chips grow in, and the other way round.
    final labelScale = _grow((1 - 2 * expand) * reveal);
    final chipScale = _grow((2 * expand - 1) * reveal);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: !interactive
            ? null
            : () {
                store.goToDate(iso);
                store.setLastTab(TabId.today);
                context.go('/day');
              },
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(10),
              border: selected && !isToday ? Border.all(color: cs.primary, width: 1.5) : null,
            ),
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                if (lunar.isSilDay && inMonth)
                  Positioned(
                    top: 3,
                    right: 3,
                    child: Transform.scale(scale: _grow(reveal), child: const SilMark(size: 13)),
                  ),
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(2, 6, 2, 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Transform.scale(
                            scale: _grow(reveal),
                            child: StrokeText(
                              lunar.moonDayKhmer,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: onFill?.withValues(alpha: 0.78) ?? cs.onSurfaceVariant,
                                fontSize: 10,
                                height: 1.1,
                              ),
                            ),
                          ),
                          StrokeText(
                            '${day.day}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: onFill ?? color,
                              fontWeight: FontWeight.w500,
                              fontSize: 16,
                              height: 1.25,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          if (expand < 0.5)
                            Transform.scale(
                              scale: labelScale,
                              child: StrokeText(
                                lunar.khmerMonth,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: onFill?.withValues(alpha: 0.78) ?? cs.onSurfaceVariant,
                                  fontSize: 8,
                                  height: 1.2,
                                ),
                              ),
                            )
                          else
                            for (final c in chips)
                              Transform.scale(
                                scale: chipScale,
                                child: Container(
                                  width: 64,
                                  margin: const EdgeInsets.only(top: 1),
                                  padding: const EdgeInsets.symmetric(horizontal: 2),
                                  color: dayToneColor(context, colorKind(c)).withValues(alpha: 0.18),
                                  child: Text(
                                    obsTitle(c, store.lang),
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 8, color: dayToneColor(context, colorKind(c))),
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (expand < 0.5 && mark)
                  Positioned(
                    bottom: 4,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Transform.scale(
                        scale: labelScale,
                        child: Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
                        ),
                      ),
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
