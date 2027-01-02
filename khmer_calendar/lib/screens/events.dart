import 'package:flutter/material.dart';

import '../calendar/chhankitek.dart';
import '../calendar/observances.dart';
import '../dates.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/holiday_info.dart';
import '../widgets/obs_row.dart';
import '../widgets/overlay_page.dart';
import '../widgets/segmented_list.dart';
import '../widgets/sil_mark.dart';
import '../widgets/swipe_delete.dart';
import '../widgets/task_sheet.dart';
import '../widgets/wheel_picker.dart';
import '../widgets/create_button.dart';
import '../widgets/event_sheet.dart';

class EventsPage extends StatelessWidget {
  const EventsPage({super.key, required this.store});
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return WatchStore(
      store: store,
      builder: (context, store) => _EventsBody(store: store),
    );
  }
}

class _EventFilter {
  const _EventFilter(this.id, this.labelKey, this.icon);
  final String id;
  final String labelKey;
  final IconData? icon;
}

const _eventFilters = [
  _EventFilter('all', 'filterAll', Icons.apps_rounded),
  _EventFilter('mine', 'filterMine', Icons.event_rounded),
  _EventFilter('holiday', 'filterHoliday', Icons.flag_rounded),
  _EventFilter('other', 'filterOtherHoliday', Icons.celebration_rounded),
  _EventFilter('task', 'filterTask', Icons.task_alt_rounded),
  _EventFilter('sil', 'silDay', null),
];

const _phoneFilter = _EventFilter('phone', 'filterPhone', Icons.smartphone);

String _filterOf(String stored) {
  if (stored == 'tasks') return 'task';
  if (stored == 'holidays') return 'all';
  if (stored == 'phone') return 'phone';
  return _eventFilters.any((f) => f.id == stored) ? stored : 'all';
}

class _EventsBody extends StatefulWidget {
  const _EventsBody({required this.store});
  final AppStore store;

  @override
  State<_EventsBody> createState() => _EventsBodyState();
}

class _EventsBodyState extends State<_EventsBody> {
  static const _centerKey = Key('events-center');

  AppStore get store => widget.store;
  late int _anchor = fromIso(widget.store.cursor).year;
  String _cacheFilter = '';
  List<CalendarEvent>? _cacheEvents;
  final _cache = <int, Map<String, List<Observance>>>{};

  late final ValueNotifier<int> _shownYear = ValueNotifier<int>(_anchor);
  String _shownKey = '';
  String _viewKeyNow = '';
  final _viewBox = GlobalKey();
  final _probes = <int, BuildContext>{};
  var _syncQueued = false;

  @override
  void dispose() {
    _shownYear.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 && (n is ScrollUpdateNotification || n is ScrollEndNotification) && !_syncQueued) {
      _syncQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncYear());
    }
    return false;
  }

  void _syncYear() {
    _syncQueued = false;
    if (!mounted) return;
    final view = _viewBox.currentContext?.findRenderObject();
    if (view is! RenderBox || !view.attached || !view.hasSize) return;
    final top = view.localToGlobal(Offset.zero).dy + 1;
    int? atTop;
    var atTopY = double.negativeInfinity;
    int? first;
    var firstY = double.infinity;
    _probes.forEach((year, ctx) {
      if (!ctx.mounted) return;
      final box = ctx.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      final y = box.localToGlobal(Offset.zero).dy;
      if (y <= top && y + box.size.height > top && y > atTopY) {
        atTop = year;
        atTopY = y;
      }
      if (y < firstY) {
        first = year;
        firstY = y;
      }
    });
    final year = atTop ?? first;
    if (year == null) return;
    _shownKey = _viewKeyNow;
    if (_shownYear.value != year) _shownYear.value = year;
  }

  Map<String, List<Observance>> _yearGroups(String filter, int year) {
    if (_cacheFilter != filter || !identical(_cacheEvents, store.shownEvents)) {
      _cache.clear();
      _cacheFilter = filter;
      _cacheEvents = store.shownEvents;
    }
    if (_cache.length >= 40 && !_cache.containsKey(year)) _cache.clear();
    return _cache[year] ??= () {
      final groups = <String, List<Observance>>{};
      for (final o in yearObservances(year, store.shownEvents)) {
        final keep = switch (filter) {
          'holiday' => o.kind == Kind.holiday && o.holidayType == HolidayType.public,
          'other' => o.kind == Kind.holiday && o.holidayType != HolidayType.public,
          'sil' => o.kind == Kind.sil,
          'phone' => isPhoneEventId(o.eventId),
          _ => true,
        };
        if (keep) groups.putIfAbsent(o.date.substring(0, 7), () => []).add(o);
      }
      return groups;
    }();
  }

  void _openObs(BuildContext context, Observance item) {
    store.goToDate(item.date);
    if (item.kind == Kind.event && item.eventId != null) {
      openEvent(context, store, item.eventId!);
      return;
    }
    showHolidayInfo(context, store, item);
  }

  Widget _filterBar(BuildContext context, String filter) {
    final lang = store.lang;
    final filters = [..._eventFilters, if (store.phoneCalOn || filter == 'phone') _phoneFilter];
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final f = filters[i];
          return ChoiceChip(
            showCheckmark: false,
            avatar: f.icon == null ? const SilMark(size: 18) : Icon(f.icon, size: 18),
            label: Text(t(lang, f.labelKey)),
            selected: filter == f.id,
            onSelected: (_) => store.setLastEventsPane(f.id),
          );
        },
      ),
    );
  }

  Widget _yearBlock(BuildContext context, int year, String filter, bool wide, bool xl) {
    final lang = store.lang;
    final cs = Theme.of(context).colorScheme;
    final groups = _yearGroups(filter, year);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 16, 0),
          child: Text('$year', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        ),
        if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 16, 8),
            child: Text(t(lang, filter == 'phone' ? 'noPhoneEvents' : 'noItemsYear'), style: TextStyle(color: cs.onSurfaceVariant)),
          )
        else if (xl)
          _holidayGrid(context, groups, 3)
        else if (wide)
          _holidayGrid(context, groups, 2)
        else
          for (final e in groups.entries) _holidayGroup(context, e.key, e.value),
        const SizedBox(height: 8),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = store.lang;
    final filter = _filterOf(store.lastEventsPane);
    final isTask = filter == 'task';
    final isList = isTask || filter == 'mine';
    final today = todayIso();
    final now = fromIso(today);
    final tasks = store.events.where((e) => !e.isEvent).toList();
    final current = tasks.where((e) => e.done != true && (e.date.isEmpty || eventNextDate(e, now).compareTo(today) >= 0)).toList();
    final overdue = tasks.where((e) => e.done != true && e.date.isNotEmpty && eventNextDate(e, now).compareTo(today) < 0).toList();
    final done = tasks.where((e) => e.done == true).toList();
    final custom = store.events.where((e) => e.isEvent).toList();
    String lastDay(CalendarEvent e) => e.repeat.isEmpty ? (e.endDate ?? e.date) : eventNextDate(e, now);
    String startKey(CalendarEvent e) => '${eventNextDate(e, now)} ${e.startTime ?? ''}';
    final upcoming = custom.where((e) => lastDay(e).compareTo(today) >= 0).toList()..sort((a, b) => startKey(a).compareTo(startKey(b)));
    final past = custom.where((e) => lastDay(e).compareTo(today) < 0).toList()..sort((a, b) => b.date.compareTo(a.date));
    final wide = MediaQuery.sizeOf(context).width >= mediumBreak;
    final xl = MediaQuery.sizeOf(context).width >= xlBreak;
    _viewKeyNow = '$filter-$_anchor';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Row(
            children: [
              Expanded(child: Text(t(lang, 'events'), style: Theme.of(context).textTheme.headlineSmall)),
              if (!isList)
                ValueListenableBuilder<int>(
                  valueListenable: _shownYear,
                  builder: (context, shown, _) {
                    final year = _shownKey == _viewKeyNow ? shown : _anchor;
                    return TextButton.icon(
                      onPressed: () async {
                        final pick = await showYearWheel(context, lang: lang, year: year);
                        if (pick == null || !mounted) return;
                        final cur = fromIso(store.cursor);
                        setState(() => _anchor = pick);
                        _shownKey = '$filter-$pick';
                        _shownYear.value = pick;
                        store.setCursor(isoOf(DateTime(pick, cur.month, 1)));
                      },
                      icon: const Icon(Icons.expand_more),
                      label: Text('$year'),
                    );
                  },
                ),
              if (isList || filter == 'all')
                CreateButton(store: store),
            ],
          ),
        ),
        _filterBar(context, filter),
        const SizedBox(height: 4),
        Expanded(
          child: !isList
              ? SizedBox.expand(
                  key: _viewBox,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScroll,
                    child: CustomScrollView(
                      key: ValueKey('$filter-$_anchor'),
                      center: _centerKey,
                      slivers: [
                        SliverList.builder(
                          itemCount: _anchor - calendarStartYear,
                          itemBuilder: (c, i) => _YearProbe(year: _anchor - 1 - i, registry: _probes, child: _yearBlock(c, _anchor - 1 - i, filter, wide, xl)),
                        ),
                        SliverList.builder(
                          key: _centerKey,
                          itemCount: calendarEndYear - _anchor + 1,
                          itemBuilder: (c, i) => _YearProbe(year: _anchor + i, registry: _probes, child: _yearBlock(c, _anchor + i, filter, wide, xl)),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: centeredPagePadding(MediaQuery.sizeOf(context).width, maxWidth: listMaxWidth, base: const EdgeInsets.only(bottom: 16)),
                  children: [
                    if (isTask) ...[
                      _taskGroup(context, t(lang, 'overdue'), overdue, true),
                      _taskGroup(context, t(lang, 'currentTasks'), current, false),
                      _taskGroup(context, t(lang, 'completed'), done, false),
                    ] else ...[
                      _eventGroup(context, t(lang, 'upcomingEvents'), upcoming, false),
                      _eventGroup(context, t(lang, 'pastEvents'), past, true),
                    ],
                    if (isTask ? tasks.isEmpty : custom.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(t(lang, isTask ? 'noTasks' : 'noMyEvents')),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _holidayGrid(BuildContext context, Map<String, List<Observance>> groups, int cols) {
    final entries = groups.entries.toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        children: [
          for (var r = 0; r < (entries.length / cols).ceil(); r++)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < cols; c++)
                  Expanded(
                    child: r * cols + c < entries.length
                        ? _holidayGroup(context, entries[r * cols + c].key, entries[r * cols + c].value)
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _holidayGroup(BuildContext context, String key, List<Observance> list) {
    final lang = store.lang;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 4),
          child: Text(
            formatMonthTitle(fromIso('$key-01'), lang),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
          ),
        ),
        for (final item in list)
          ObsRow(
            item: item,
            lang: lang,
            showWeekday: true,
            padDay: true,
            onTap: () => _openObs(context, item),
          ),
      ],
    );
  }

  Widget _eventGroup(BuildContext context, String title, List<CalendarEvent> list, bool past) {
    if (list.isEmpty) return const SizedBox.shrink();
    final lang = store.lang;
    final cs = Theme.of(context).colorScheme;
    final now = fromIso(todayIso());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(title, color: past ? cs.onSurfaceVariant : cs.primary),
        for (final e in list)
          swipeToDelete(
            context: context,
            key: 'mine-${e.id}',
            confirm: true,
            lang: lang,
            onDelete: () => store.deleteEvent(e.id),
            child: ListTile(
              leading: Icon(Icons.event, color: e.color == 0 ? cs.primary : Color(e.color)),
              title: Text(e.title, style: TextStyle(decoration: e.isCancelled ? TextDecoration.lineThrough : null, fontWeight: FontWeight.bold)),
              subtitle: Text([
                eventWhenLabel(past ? e.date : eventNextDate(e, now), e.startTime, e.allDay, lang),
                if (e.repeat.isNotEmpty) t(lang, repeatLabelKey(e.repeat)),
                if (e.location.isNotEmpty) e.location,
                if (e.status.isNotEmpty) t(lang, eventStatusKey(e.status)),
              ].join(' · ')),
              onTap: () => showEventSheet(context, store: store, editing: e),
            ),
          ),
      ],
    );
  }

  Widget _taskGroup(BuildContext context, String title, List<CalendarEvent> list, bool overdue) {
    if (list.isEmpty) return const SizedBox.shrink();
    final lang = store.lang;
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(title, color: overdue ? cs.error : cs.primary),
        for (final e in list)
          swipeToDelete(
            context: context,
            key: e.id,
            confirm: true,
            lang: lang,
            onDelete: () => store.deleteEvent(e.id),
            child: ListTile(
              leading: Checkbox(value: e.done ?? false, onChanged: (_) => store.toggleEventDone(e.id)),
              title: Text(e.title, style: TextStyle(decoration: e.done == true ? TextDecoration.lineThrough : null, fontWeight: FontWeight.bold)),
              subtitle: Text([
                eventWhenLabel(e.done == true ? e.date : eventNextDate(e, fromIso(todayIso())), e.startTime, e.allDay, lang),
                if (e.repeat.isNotEmpty) t(lang, repeatLabelKey(e.repeat)),
              ].join(' · ')),
              onTap: () => showTaskSheet(context, store: store, editing: e),
            ),
          ),
      ],
    );
  }
}

class _YearProbe extends StatefulWidget {
  const _YearProbe({required this.year, required this.registry, required this.child});
  final int year;
  final Map<int, BuildContext> registry;
  final Widget child;

  @override
  State<_YearProbe> createState() => _YearProbeState();
}

class _YearProbeState extends State<_YearProbe> {
  @override
  void initState() {
    super.initState();
    widget.registry[widget.year] = context;
  }

  @override
  void didUpdateWidget(_YearProbe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.year != widget.year) {
      if (identical(oldWidget.registry[oldWidget.year], context)) oldWidget.registry.remove(oldWidget.year);
      widget.registry[widget.year] = context;
    }
  }

  @override
  void dispose() {
    if (identical(widget.registry[widget.year], context)) widget.registry.remove(widget.year);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
