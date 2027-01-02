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
import '../widgets/create_button.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key, required this.store});
  final AppStore store;

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> with SingleTickerProviderStateMixin {
  static const _lunarH = 46.0;
  static const _wdH = 24.0;
  static const _gridTop = _lunarH + _wdH + 4;

  final _yearsJump = YearsJump();
  late final ValueNotifier<int> _topYear = ValueNotifier<int>(fromIso(widget.store.cursor).year);
  final _yearsKey = GlobalKey<YearsGridState>();
  String _returnView = 'month';
  String _lastView = '';
  final _scrolls = ScrollMemory();
  final _zoom = ZoomController();

  // Where the years list was before a pinch started moving it.
  double? _yearsFrom;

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

  void _openDay(DateTime day) {
    store.goToDate(isoOf(day));
    store.setLastTab(TabId.today);
    context.go('/day');
  }

  void _openObs(Observance item) {
    store.goToDate(item.date);
    if (item.kind == Kind.event && item.eventId != null) {
      openEvent(context, store, item.eventId!);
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

        if (_lastView != view) _scrolls.keepOnly(_lastView);
        _lastView = view;

        final viewIndex = calViewIds.indexOf(view);
        String? peekKey(int steps) {
          final j = viewIndex + steps;
          if (j < 0 || j >= calViewIds.length) return null;
          return calViewIds[j];
        }

        return PinchZoom(
          onStart: (focal) {
            if (_zoom.liveStep.value == null) _yearsFrom = null;
            _zoom.start(focal);
          },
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

  Widget _bodyFor(String v, double reveal) {
    final cursor = fromIso(store.cursor);
    return switch (v) {
      'years' => YearsGrid(
          memory: _scrolls,
          key: _yearsKey,
          store: store,
          initialYear: cursor.year,
          jump: _yearsJump,
          onTopYear: (y) => _topYear.value = y,
          onPickMonth: _pickMonth,
        ),
      'week' => WeekPager(memory: _scrolls, store: store, onOpenObs: _openObs, onOpenDay: _openDay),
      'day' => DayView(memory: _scrolls, store: store, onOpenObs: _openObs, onOpenDay: _openDay),
      _ => _monthBody(v, reveal),
    };
  }

  Widget _sideWidget() {
    final cursor = fromIso(store.cursor);
    final items = monthObservances(cursor, store.shownEvents).where((i) => i.kind != Kind.sil).toList();
    final custom = {for (final e in store.events) if (e.isEvent) e.id};
    final holidays = items.where((i) => i.kind != Kind.event || custom.contains(i.eventId)).toList();
    final tasks = items.where((i) => i.kind == Kind.event && !isPhoneEventId(i.eventId) && !custom.contains(i.eventId)).toList();
    final phone = items.where((i) => isPhoneEventId(i.eventId)).toList();
    return _sideList(store.lang, holidays, tasks, phone, store.selected);
  }

  bool get _wideScreen => MediaQuery.sizeOf(context).width >= wideBreak;
  double get _sideW => MediaQuery.sizeOf(context).width >= xlBreak ? 440.0 : 380.0;

  Widget _monthBody(String v, double reveal) {
    final cursor = fromIso(store.cursor);
    final wide = _wideScreen && v == 'month';
    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _monthBlock(cursor, fill: true, full: false, reveal: reveal)),
          VerticalDivider(width: 1, color: Theme.of(context).colorScheme.outlineVariant),
          SizedBox(
            width: _sideW,
            child: SingleChildScrollView(child: _sideWidget()),
          ),
        ],
      );
    }
    if (v == 'monthFull') return _monthBlock(cursor, fill: true, full: true, reveal: reveal);
    return RememberedScroll(
      memory: _scrolls,
      view: 'month',
      at: store.cursor.substring(0, 7),
      builder: (controller) => ListView(
        controller: controller,
        children: [
          _monthBlock(cursor, fill: false, full: false, reveal: reveal),
          _sideWidget(),
        ],
      ),
    );
  }

  static double _nearStart(double t) => 1 - _smooth(t / 0.3);

  double get _weekShift {
    final saved = _scrolls.read('week', store.cursor);
    if (saved == null) return 0;
    return saved - weekIndexOf(fromIso(store.cursor), store.weekStartsOn) * weekBlockH;
  }

  static double _smooth(double x) => Curves.easeInOutCubic.transform(x.clamp(0.0, 1.0).toDouble());

  static double _after(double t, double from) => _smooth((t - from) / (1 - from));

  static double _before(double t, double to) => _smooth(t / to);

  final _memoCache = <String, Object>{};
  String _memoKey = '';
  DateTime _memoAt = DateTime(2000);

  T _memo<T extends Object>(BuildContext context, String name, T Function() make) {
    final now = DateTime.now();
    final key = '${store.cursor}|${store.selected}|${store.weekStartsOn}|${store.lang.name}|${Theme.of(context).brightness.name}';
    if (key != _memoKey || now.difference(_memoAt) > const Duration(milliseconds: 250)) {
      _memoCache.clear();
      _memoKey = key;
    }
    _memoAt = now;
    return (_memoCache[name] ??= make()) as T;
  }

  void _scrollYearsAfterFrame(double offset) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _yearsKey.currentState?.scrollTo(offset);
    });
  }

  // Zooming in from the years list scrolls until the month that grows is on screen.
  // The scroll follows the pinch, so pinching back returns to where it was.
  double? _yearsOffsetAt(Size s, DateTime month, double t) {
    final now = _yearsKey.currentState?.scrollOffset;
    if (store.calView != 'years' || now == null) return now;
    final from = _yearsFrom ??= now;
    final grid = YearsGridState.miniGridRect(s, month, 0);
    final highest = math.max(0.0, grid.top - YearsGridState.monthLabelH);
    final lowest = math.min(highest, math.max(0.0, grid.bottom + 8 - s.height));
    final to = from.clamp(lowest, highest).toDouble();
    final offset = from + (to - from) * _smooth(t / 0.3);
    if ((offset - now).abs() > 0.5) _scrollYearsAfterFrame(offset);
    return offset;
  }

  Widget _morphFrame(BuildContext context, Size s, int lower, double t) {
    final yearsFrom = _yearsFrom;
    if (t <= 0 && lower == 0 && yearsFrom != null && store.calView == 'years') _scrollYearsAfterFrame(yearsFrom);
    if (t <= 0) return _bodyFor(calViewIds[lower], 1);
    if (t >= 1) return _bodyFor(calViewIds[lower + 1], 1);
    final pair = '${calViewIds[lower]}>${calViewIds[lower + 1]}';
    final frame = switch (pair) {
      'years>month' => _yearsMonthMorph(context, s, t),
      'month>monthFull' => _monthMorph(context, s, t),
      'monthFull>week' => _fullWeekMorph(context, s, t),
      'week>day' => _weekDayMorph(context, s, t),
      _ => _bodyFor(calViewIds[lower + 1], 1),
    };
    return Builder(
      builder: (scopeContext) {
        final scope = ZoomScope.maybeOf(scopeContext);
        if (scope != null && !scope.isPinching) {
          if (scope.isClosing && scope.onReopen != null) {
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: scope.onReopen,
              child: IgnorePointer(child: frame),
            );
          }
          // When opening, keep inner UI interactive like normal UI.
          if (scope.isOpening) return frame;
        }
        return IgnorePointer(child: frame);
      },
    );
  }

  ({Rect grid, double sideW, bool wide}) _monthLayout(Size s) {
    if (_wideScreen) {
      final sideW = _sideW;
      final bw = s.width - sideW - 1;
      return (grid: Rect.fromLTWH(8, _gridTop, bw - 16, s.height - _gridTop), sideW: sideW, wide: true);
    }
    final w = s.width - 16;
    final rowH = ((w / 7) / 0.88).clamp(44.0, 72.0).toDouble();
    return (grid: Rect.fromLTWH(8, _gridTop, w, rowH * 6), sideW: 0, wide: false);
  }

  Widget _yearsMonthMorph(BuildContext context, Size s, double t) {
    final cursor = fromIso(store.cursor);
    final lang = store.lang;
    final month = DateTime(cursor.year, cursor.month, 1);
    final lay = _monthLayout(s);
    final src = YearsGridState.miniGridRect(s, month, _yearsOffsetAt(s, month, t));
    final dst = lay.grid;
    final sx = math.pow(dst.width / src.width, t).toDouble();
    final sy = math.pow(dst.height / src.height, t).toDouble();
    final c = Offset.lerp(src.center, dst.center, t)!;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final cs = Theme.of(context).colorScheme;
    final e = _after(t, 0.3);

    final yearsView = _memo<Widget>(context, 'years', () => RepaintBoundary(child: _bodyFor('years', 1)));
    final years = Transform.translate(
      offset: c,
      child: Transform(
        alignment: Alignment.topLeft,
        transform: Matrix4.diagonal3Values(sx, sy, 1),
        child: Transform.translate(offset: Offset(-src.center.dx, -src.center.dy), child: yearsView),
      ),
    );

    final ws = store.weekStartsOn;
    final cells = _memo<List<_MorphCell>>(context, 'ymCells', () {
      final today = todayIso();
      return [
        for (final day in monthGrid(month, ws))
          _MorphCell.of(context, day, inMonth: sameMonth(day, month), today: today, selected: store.selected, events: store.shownEvents),
      ];
    });
    final gridRect = Rect.fromCenter(center: c, width: src.width * sx, height: src.height * sy);
    final grid = Positioned.fromRect(
      rect: gridRect,
      child: CustomPaint(
        painter: _MorphGridPainter(
          cells: cells,
          t: t,
          details: _after(t, 0.45),
          miniPx: (src.height / 6 * 0.62).clamp(8.0, 13.0).toDouble(),
          bg: bg,
          primary: cs.primary,
        ),
      ),
    );

    final topW = lay.wide ? s.width - lay.sideW - 1 : s.width;
    final topContent = _memo<Widget>(
      context,
      'ymTop${s.width}',
      () => RepaintBoundary(
        child: ColoredBox(
          color: bg,
          child: Column(children: [_lunarLine(cursor, lang), _weekdays(lang), const SizedBox(height: 4)]),
        ),
      ),
    );
    final top = Positioned(
      left: 0,
      top: 0,
      width: topW,
      height: _gridTop,
      child: ClipRect(child: Transform.translate(offset: Offset(0, -(1 - e) * _gridTop), child: topContent)),
    );

    Widget? side;
    if (lay.wide) {
      final sideContent = _memo<Widget>(
        context,
        'ymSideW${s.width}',
        () => RepaintBoundary(
          child: ColoredBox(
            color: bg,
            child: Row(
              children: [
                VerticalDivider(width: 1, color: cs.outlineVariant),
                Expanded(
                  child: SingleChildScrollView(physics: const NeverScrollableScrollPhysics(), child: _sideWidget()),
                ),
              ],
            ),
          ),
        ),
      );
      side = Positioned(
        right: 0,
        top: 0,
        bottom: 0,
        width: lay.sideW + 1,
        child: ClipRect(child: Transform.translate(offset: Offset((1 - e) * (lay.sideW + 1), 0), child: sideContent)),
      );
    } else if (dst.bottom < s.height - 1) {
      final sideContent = _memo<Widget>(
        context,
        'ymSide${s.width}x${s.height}',
        () => RepaintBoundary(
          child: ColoredBox(
            color: bg,
            child: SingleChildScrollView(physics: const NeverScrollableScrollPhysics(), child: _sideWidget()),
          ),
        ),
      );
      side = Positioned(
        left: 0,
        right: 0,
        top: dst.bottom,
        bottom: 0,
        child: ClipRect(child: Transform.translate(offset: Offset(0, (1 - e) * (s.height - dst.bottom)), child: sideContent)),
      );
    }

    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.hardEdge,
      children: [Positioned.fill(child: years), grid, top, if (side != null) side],
    );
  }

  Widget _monthMorph(BuildContext context, Size s, double f) {
    final cursor = fromIso(store.cursor);
    final lang = store.lang;
    final wide = _wideScreen;
    final away = _before(f, 0.6);
    final grow = _after(f, 0.15);
    Widget grid() => ClipRect(child: _slide(cursor, expand: f, reveal: 1));
    final side = _memo<Widget>(
      context,
      'mmSide${s.width}',
      () => SingleChildScrollView(physics: const NeverScrollableScrollPhysics(), child: _sideWidget()),
    );
    if (wide) {
      final sideW = _sideW;
      final cs = Theme.of(context).colorScheme;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              children: [
                _lunarLine(cursor, lang),
                _weekdays(lang),
                Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 0), child: grid())),
              ],
            ),
          ),
          ClipRect(
            child: SizedBox(
              width: (sideW + 1) * (1 - away),
              child: OverflowBox(
                alignment: Alignment.centerLeft,
                minWidth: sideW + 1,
                maxWidth: sideW + 1,
                child: Row(
                  children: [
                    VerticalDivider(width: 1, color: cs.outlineVariant),
                    SizedBox(width: sideW, child: side),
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
    final g1 = s.height - _lunarH - _wdH - 4;
    final gh = g0 + (g1 - g0) * grow;
    return ClipRect(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Transform.translate(
          offset: Offset(0, -(_scrolls.read('month', store.cursor.substring(0, 7)) ?? 0) * _nearStart(f)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _lunarLine(cursor, lang),
            _weekdays(lang),
            Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 0), child: SizedBox(height: gh, child: grid())),
            ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: 1 - away,
                child: Transform.translate(offset: Offset(away * s.width, 0), child: side),
              ),
            ),
          ],
          ),
        ),
      ),
    );
  }


  Widget _fullWeekMorph(BuildContext context, Size s, double t) {
    final ws = store.weekStartsOn;
    final lang = store.lang;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final gy = _lunarH + _wdH + 4;
    final cw = (s.width - 16) / 7;
    final ch = (s.height - gy) / 6;
    final weekW = s.width > contentMaxWidth ? contentMaxWidth : s.width;
    final weekX = (s.width - weekW) / 2 + 8;
    final rowW = weekW - 16;
    final d = _memo<_WeekMorphData>(context, 'fw${s.width}x${s.height}', () {
      final cursor = fromIso(store.cursor);
      final month = DateTime(cursor.year, cursor.month, 1);
      final days = monthGrid(month, ws);
      var idx = days.indexWhere((x) => isoOf(x) == store.cursor);
      if (idx < 0) idx = 0;
      final star = idx ~/ 7;
      final chips = monthObservances(month, store.shownEvents).where((i) => i.kind != Kind.sil).toList();
      final today = todayIso();
      Widget cell(int i) {
        final day = days[i];
        final iso = isoOf(day);
        return SizedBox(
          width: cw,
          height: ch,
          child: _DayCell(
            day: day,
            inMonth: sameMonth(day, month),
            selected: iso == store.selected,
            isToday: iso == today,
            store: store,
            interactive: false,
            expand: 1,
            reveal: 1,
            chips: chips.where((o) => o.date == iso).take(3).toList(),
            onOpenDay: _openDay,
          ),
        );
      }

      Widget monthRow(int r) => RepaintBoundary(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(children: [for (var c = 0; c < 7; c++) cell(r * 7 + c)]),
            ),
          );

      final weekStart = days[star * 7];
      return _WeekMorphData(
        weekStart: weekStart,
        star: star,
        starDayIndex: idx % 7,
        starRow: monthRow(star),
        otherRows: [
          for (var r = 0; r < 6; r++) r == star ? const SizedBox.shrink() : monthRow(r),
        ],
        dayRows: [
          for (final row in buildWeekDayRows(store, weekStart, _openObs, _openDay))
            RepaintBoundary(child: row),
        ],
        head: RepaintBoundary(
          child: ColoredBox(
            color: bg,
            child: WeekHead(start: weekStart, lang: lang, isThisWeek: weekStartOf(DateTime.now(), ws) == weekStart),
          ),
        ),
        weekdays: RepaintBoundary(child: _weekdays(lang)),
        lunar: RepaintBoundary(
          child: ColoredBox(color: bg, child: _lunarLine(cursor, lang)),
        ),
      );
    });

    // True parallel expansion: the selected week band opens smoothly to fill the
    // screen while surrounding month rows ride its top/bottom edges out of view.
    // The real Week day cards glide in simultaneously — no shrink-to-zero gap,
    // no diagonal flying numbers, and no aspect-ratio distortion.
    final e = _smooth(t);
    final bandTop = gy + d.star * ch;
    final bandBottom = bandTop + ch;
    final clipTop = bandTop * (1 - e);
    final clipBottom = bandBottom + (s.height - bandBottom) * e;
    final shift = _weekShift * _nearStart(1 - t);

    final weekAlpha = _smooth((t - 0.04) / 0.54);
    final monthRowAlpha = (1 - _smooth(t / 0.48)).clamp(0.0, 1.0);
    final otherAlpha = (1 - _smooth((t - 0.12) / 0.72) * 0.85).clamp(0.0, 1.0);
    final monthHeadAlpha = (1 - _smooth(t / 0.42)).clamp(0.0, 1.0);
    final topShift = clipTop - bandTop;
    final bottomShift = clipBottom - bandBottom;
    final weekScale = 0.94 + 0.06 * e;
    final starRowScale = 1.0 + 0.08 * e;
    final starCenterY = bandTop + ch / 2;
    final weekHeadTop = clipTop + (0.0 - clipTop) * e - shift;

    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.hardEdge,
      children: [
        // 1. Opening Week view clipped precisely to the parting week band.
        Positioned(
          left: 0,
          right: 0,
          top: clipTop,
          height: math.max(0.0, clipBottom - clipTop),
          child: ClipRect(
            child: ColoredBox(
              color: bg,
              child: OverflowBox(
                alignment: Alignment.topCenter,
                minWidth: s.width,
                maxWidth: s.width,
                minHeight: s.height,
                maxHeight: s.height,
                child: Transform.translate(
                  offset: Offset(0, -clipTop),
                  child: Opacity(
                    opacity: weekAlpha,
                    child: Transform.scale(
                      scale: weekScale,
                      alignment: Alignment(0, s.height > 0 ? (starCenterY / s.height) * 2 - 1 : 0.0),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          for (var c = 0; c < 7; c++)
                            Positioned(
                              left: weekX,
                              width: rowW,
                              top: weekHeadH + c * weekDayH - shift + (c - d.starDayIndex) * 18.0 * (1 - e),
                              height: weekDayH,
                              child: d.dayRows[c],
                            ),
                          Positioned(
                            left: weekX,
                            right: weekX,
                            top: weekHeadTop,
                            height: weekHeadH,
                            child: d.head,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        // 2. Outgoing selected month row cross-fades cleanly in place without shrinking.
        if (monthRowAlpha > 0.005)
          Positioned(
            left: 0,
            top: bandTop,
            width: s.width,
            height: ch,
            child: IgnorePointer(
              child: Opacity(
                opacity: monthRowAlpha,
                child: Transform.scale(
                  scale: starRowScale,
                  child: d.starRow,
                ),
              ),
            ),
          ),
        // 3. Surrounding month rows glide cleanly away attached to the opening edges.
        if (otherAlpha > 0.005) ...[
          for (var r = 0; r < 6; r++)
            if (r != d.star)
              Positioned(
                left: 0,
                top: gy + r * ch + (r < d.star ? topShift : bottomShift),
                width: s.width,
                height: ch,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: otherAlpha,
                    child: d.otherRows[r],
                  ),
                ),
              ),
        ],
        // 4. Month lunar & weekday header glides upward with the top month rows.
        if (monthHeadAlpha > 0.005) ...[
          Positioned(
            left: 0,
            right: 0,
            top: topShift,
            height: _lunarH,
            child: IgnorePointer(child: Opacity(opacity: monthHeadAlpha, child: d.lunar)),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: _lunarH + topShift,
            height: _wdH,
            child: IgnorePointer(child: Opacity(opacity: monthHeadAlpha, child: d.weekdays)),
          ),
        ],
      ],
    );
  }

  Widget _weekDayMorph(BuildContext context, Size s, double t) {
    final ws = store.weekStartsOn;
    final lang = store.lang;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bg = theme.scaffoldBackgroundColor;
    final weekW = s.width > contentMaxWidth ? contentMaxWidth : s.width;
    final weekX = (s.width - weekW) / 2 + 8;
    final rowW = weekW - 16;
    final d = _memo<_DayMorphData>(context, 'wd${s.width}x${s.height}', () {
      final cursor = fromIso(store.cursor);
      final start = weekStartOf(cursor, ws);
      return _DayMorphData(
        start: start,
        star: ((cursor.weekday % 7) - ws + 7) % 7,
        rows: [for (final r in buildWeekDayRows(store, start, _openObs, _openDay)) RepaintBoundary(child: r)],
        day: RepaintBoundary(
          child: SizedBox(width: s.width, height: s.height, child: DayView(memory: _scrolls, store: store, onOpenObs: _openObs, onOpenDay: _openDay)),
        ),
        head: RepaintBoundary(
          child: WeekHead(start: start, lang: lang, isThisWeek: weekStartOf(DateTime.now(), ws) == start),
        ),
      );
    });

    // Zooming in from the week list scrolls just enough to show the whole day that grows.
    // At t = 0 the shift is the real scroll position, so pinching back returns to it.
    var shift = _weekShift * _nearStart(t);
    if (store.calView == 'week') {
      final from = _weekShift;
      final highest = weekHeadH + d.star * weekDayH;
      final lowest = math.min(highest, highest + weekDayH - s.height);
      final to = from.clamp(lowest, highest).toDouble();
      shift = from + (to - from) * _smooth(t / 0.3);
    }

    // True parallel container transform: the selected day card expands smoothly
    // into the full Day timeline while neighboring rows stay glued to its top and
    // bottom edges — zero blank gap, zero shrink-to-zero box, zero aspect warping.
    final e = _smooth(t);
    final row = Rect.fromLTWH(weekX, weekHeadH + d.star * weekDayH - shift, rowW, weekDayH);
    final full = Rect.fromLTWH(0, 0, s.width, s.height);
    final cardRect = Rect.lerp(row, full, e)!;
    final insetV = 3.0 * (1 - e);
    final visualRect = Rect.fromLTRB(cardRect.left, cardRect.top + insetV, cardRect.right, cardRect.bottom - insetV);
    final radius = 16.0 * (1 - e);

    final topShift = cardRect.top - row.top;
    final bottomShift = cardRect.bottom - row.bottom;
    final otherAlpha = (1 - e * 0.78).clamp(0.0, 1.0);
    final rowAlpha = (1 - _smooth(t / 0.42)).clamp(0.0, 1.0);
    final dayAlpha = _smooth((t - 0.06) / 0.50);

    final starIso = isoOf(addDays(d.start, d.star));
    final isSelected = starIso == store.selected;
    final baseCardBg = isSelected
        ? Color.alphaBlend(cs.primaryContainer.withValues(alpha: 0.35), bg)
        : cs.surfaceContainerLow;
    final cardBg = Color.lerp(baseCardBg, bg, _smooth(t / 0.55))!;

    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.hardEdge,
      children: [
        // 1. Neighboring week rows ride directly against the expanding card edges.
        if (otherAlpha > 0.005) ...[
          for (var i = 0; i < 7; i++)
            if (i != d.star)
              Positioned(
                left: weekX,
                top: weekHeadH + i * weekDayH - shift + (i < d.star ? topShift : bottomShift),
                width: rowW,
                height: weekDayH,
                child: IgnorePointer(
                  child: Opacity(opacity: otherAlpha, child: d.rows[i]),
                ),
              ),
          Positioned(
            left: weekX,
            right: weekX,
            top: -shift + topShift,
            height: weekHeadH,
            child: IgnorePointer(child: Opacity(opacity: otherAlpha, child: d.head)),
          ),
        ],
        // 2. Continuously expanding card container with both views cross-fading at real scale.
        Positioned.fromRect(
          rect: visualRect,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: ColoredBox(
              color: cardBg,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (dayAlpha > 0.005)
                    OverflowBox(
                      alignment: Alignment.topCenter,
                      minWidth: s.width,
                      maxWidth: s.width,
                      minHeight: s.height,
                      maxHeight: s.height,
                      child: Transform.translate(
                        offset: Offset(0, (1 - e) * 14),
                        child: Opacity(opacity: dayAlpha, child: d.day),
                      ),
                    ),
                  if (rowAlpha > 0.005)
                    IgnorePointer(
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        minWidth: rowW,
                        maxWidth: rowW,
                        minHeight: weekDayH,
                        maxHeight: weekDayH,
                        child: Transform.translate(
                          offset: Offset(0, -insetV),
                          child: Opacity(opacity: rowAlpha, child: d.rows[d.star]),
                        ),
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
                          onPressed: () => view == 'day'
                              ? showDayWheel(context, store: store)
                              : showMonthWheel(context, store: store),
                          style: TextButton.styleFrom(
                            alignment: Alignment.centerLeft,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  view == 'day'
                                      ? (lang == Lang.en
                                          ? '${cursor.day} ${formatMonthTitle(cursor, lang)}'
                                          : '${khmerNum(cursor.day)} ${formatMonthTitle(cursor, lang)}')
                                      : formatMonthTitle(cursor, lang),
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
                  CreateButton(store: store, date: store.selected),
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
          onOpenDay: _openDay,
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
        _lunarLine(cursor, lang),
        _weekdays(lang),
        track,
      ],
    );
  }

  Widget _sideList(Lang lang, List<Observance> holidays, List<Observance> tasks, List<Observance> phone, String selected) {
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
        if (phone.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 4),
            child: Row(
              children: [
                Expanded(child: Text(t(lang, 'phoneCalTitle'), style: Theme.of(context).textTheme.titleMedium)),
                CountChip(
                  count: phone.length,
                  onTap: () {
                    store.setLastTab(TabId.events);
                    store.setLastEventsPane('phone');
                    context.go('/events');
                  },
                ),
              ],
            ),
          ),
          for (final item in phone)
            ObsRow(
              item: item,
              lang: lang,
              active: item.date == selected,
              onTap: () => _openObs(item),
            ),
        ],
      ],
    );
  }
}

double _grow(double v) => v.clamp(0.0001, 1.0).toDouble();

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.store,
    required this.interactive,
    required this.expand,
    required this.reveal,
    required this.onOpenDay,
  });
  final DateTime month;
  final AppStore store;
  final bool interactive;

  final double expand;

  final double reveal;
  final ValueChanged<DateTime> onOpenDay;

  @override
  Widget build(BuildContext context) {
    final gridDays = monthGrid(month, store.weekStartsOn);
    final today = todayIso();
    final chips = (interactive && expand >= 0.5)
        ? monthObservances(month, store.shownEvents).where((i) => i.kind != Kind.sil).toList()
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
        onOpenDay: onOpenDay,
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
    required this.onOpenDay,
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
  final ValueChanged<DateTime> onOpenDay;

  @override
  Widget build(BuildContext context) {
    final iso = isoOf(day);
    final tone = dayTone(iso, inMonth);
    final mark = hasDayMark(iso, store.shownEvents);
    final lunar = lunarOf(day);
    final cs = Theme.of(context).colorScheme;
    final color = dayToneColor(context, tone);
    final todayStyle = isToday ? todayColors(context, tone) : null;
    final fill = todayStyle?.fill ?? Colors.transparent;
    final onFill = todayStyle?.onFill;
    final labelScale = _grow((1 - 2 * expand) * reveal);
    final chipScale = _grow((2 * expand - 1) * reveal);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: !interactive ? null : () => onOpenDay(day),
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
                                  color: obsColor(context, c).withValues(alpha: 0.18),
                                  child: Text(
                                    obsTitle(c, store.lang),
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 8, color: obsColor(context, c)),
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

class _WeekMorphData {
  const _WeekMorphData({
    required this.weekStart,
    required this.star,
    required this.starDayIndex,
    required this.starRow,
    required this.otherRows,
    required this.dayRows,
    required this.head,
    required this.weekdays,
    required this.lunar,
  });

  final DateTime weekStart;
  final int star;
  final int starDayIndex;
  final Widget starRow;
  final List<Widget> otherRows;
  final List<Widget> dayRows;
  final Widget head;
  final Widget weekdays;
  final Widget lunar;
}

class _DayMorphData {
  const _DayMorphData({
    required this.start,
    required this.star,
    required this.rows,
    required this.day,
    required this.head,
  });

  final DateTime start;
  final int star;
  final List<Widget> rows;
  final Widget day;
  final Widget head;
}

class _MorphCell {
  const _MorphCell({
    required this.day,
    required this.inMonth,
    required this.color,
    required this.isToday,
    required this.selected,
    required this.mark,
    required this.fill,
    required this.detail,
    required this.moon,
    required this.label,
  });

  factory _MorphCell.of(
    BuildContext context,
    DateTime d, {
    required bool inMonth,
    required String today,
    required String selected,
    required List<CalendarEvent> events,
  }) {
    final iso = isoOf(d);
    final cs = Theme.of(context).colorScheme;
    final tone = dayTone(iso, inMonth);
    final isToday = iso == today;
    final style = isToday ? todayColors(context, tone) : null;
    final lunar = lunarOf(d);
    return _MorphCell(
      day: d.day,
      inMonth: inMonth,
      color: style?.onFill ?? dayToneColor(context, tone),
      isToday: isToday,
      selected: iso == selected,
      mark: hasDayMark(iso, events),
      fill: style?.fill ?? Colors.transparent,
      detail: style?.onFill.withValues(alpha: 0.78) ?? cs.onSurfaceVariant,
      moon: lunar.moonDayKhmer,
      label: lunar.khmerMonth,
    );
  }

  final int day;
  final bool inMonth;
  final Color color;
  final bool isToday;
  final bool selected;
  final bool mark;
  final Color fill;
  final Color detail;
  final String moon;
  final String label;
}

class _MorphGridPainter extends CustomPainter {
  const _MorphGridPainter({
    required this.cells,
    required this.t,
    required this.details,
    required this.miniPx,
    required this.bg,
    required this.primary,
  });

  final List<_MorphCell> cells;
  final double t;
  final double details;
  final double miniPx;
  final Color bg;
  final Color primary;

  static final _texts = <(String, int, double, bool), TextPainter>{};

  static TextPainter _text(String text, Color color, double size, bool bold) {
    if (_texts.length > 400) _texts.clear();
    return _texts[(text, color.toARGB32(), size, bold)] ??= TextPainter(
      text: TextSpan(
        text: text,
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

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  void _drawAt(Canvas canvas, TextPainter tp, Offset at, double scale) {
    if (scale < 0.02) return;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(scale);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cw = size.width / 7;
    final ch = size.height / 6;
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    final numScale = _lerp(miniPx, 16, t) / 16;
    final fill = Paint();
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = primary;
    for (var i = 0; i < cells.length && i < 42; i++) {
      final c = cells[i];
      final center = Offset((i % 7 + 0.5) * cw, (i ~/ 7 + 0.5) * ch);
      if (c.isToday) {
        final sq = math.min(cw, ch);
        final rect = Rect.lerp(
          Rect.fromCenter(center: center, width: sq, height: sq),
          Rect.fromCenter(center: center, width: cw - 2, height: ch - 2),
          t,
        )!;
        fill.color = c.fill;
        canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(_lerp(sq / 2, 10, t))), fill);
      } else if (c.selected && details > 0.01) {
        final rect = Rect.fromCenter(center: center, width: (cw - 2) * details, height: (ch - 2) * details);
        canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(10)), stroke);
      }
      final own = c.inMonth ? 1.0 : details;
      final numY = _lerp(center.dy, (i ~/ 7) * ch + 27, t);
      _drawAt(canvas, _text('${c.day}', c.color, 16, c.isToday), Offset(center.dx, numY), numScale * own);
      if (details > 0.01) {
        _drawAt(canvas, _text(c.moon, c.detail, 10, false), Offset(center.dx, (i ~/ 7) * ch + 11.5), details * own);
        final labelY = math.min((i ~/ 7) * ch + 42, (i ~/ 7 + 1) * ch - 6);
        _drawAt(canvas, _text(c.label, c.detail, 8, false), Offset(center.dx, labelY), details * own);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MorphGridPainter o) =>
      o.t != t || o.details != details || o.miniPx != miniPx || o.bg != bg || o.primary != primary || !identical(o.cells, cells);
}
