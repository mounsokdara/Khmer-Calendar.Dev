import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../calendar/chhankitek.dart';
import '../dates.dart';
import '../home_screen.dart';
import '../i18n.dart';
import '../notify/kinds.dart';
import '../store.dart';
import '../theme.dart';
import '../weather.dart';
import '../widgets/skeleton.dart';

const _channel = MethodChannel('khmer.permissions');

Map<String, dynamic> todayConfigDefaults() => <String, dynamic>{
      'order': <String>['date', 'clock', 'weather', 'countdown', 'events'],
      'clock': <String, dynamic>{'on': false, 'format': '12a', 'seconds': true, 'size': 1},
      'weather': <String, dynamic>{'on': false, 'city': '', 'highLow': true, 'label': true},
      'date': <String, dynamic>{'on': true, 'bigWeekday': true, 'era': true, 'ce': true, 'holiday': true},
      'countdown': <String, dynamic>{'on': false, 'holiday': true, 'sil': true},
      'events': <String, dynamic>{
        'on': false,
        'holiday': true,
        'others': true,
        'sil': true,
        'task': true,
        'max': 3,
        'days': 7,
        'time': true,
        'empty': true,
      },
      'look': <String, dynamic>{'opacity': 100, 'size': 1, 'align': 'start', 'title': true, 'tap': 'today'},
    };

class WidgetConfigPage extends StatefulWidget {
  const WidgetConfigPage({super.key, required this.store, required this.widgetId, this.pinOnSave = false});

  final AppStore store;
  final int widgetId;

  final bool pinOnSave;

  @override
  State<WidgetConfigPage> createState() => _WidgetConfigPageState();
}

class _WidgetConfigPageState extends State<WidgetConfigPage> {
  Map<String, dynamic> cfg = todayConfigDefaults();
  final open = <String>{'date', 'events'};
  List<Map<String, String>> items = const [];
  bool started = false;
  bool loaded = false;
  bool saving = false;

  Lang get lang => widget.store.lang;
  String tr(String key) => t(lang, key);

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_ready);
    WidgetsBinding.instance.addPostFrameCallback((_) => _ready());
  }

  @override
  void dispose() {
    widget.store.removeListener(_ready);
    super.dispose();
  }

  void _ready() {
    if (started || !mounted || !widget.store.hydrated) return;
    started = true;
    _load();
  }

  Future<void> _load() async {
    var next = todayConfigDefaults();
    try {
      final raw = await _channel.invokeMethod<String>('getTodayConfig', {'id': widget.widgetId});
      if (raw != null) next = _merge(next, jsonDecode(raw));
    } catch (_) {}
    List<Map<String, String>> list = const [];
    try {
      list = widgetTodayItems(widget.store);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      cfg = next;
      items = list;
      loaded = true;
    });
  }

  Map<String, dynamic> _merge(Map<String, dynamic> base, Object? saved) {
    if (saved is! Map) return base;
    for (final key in base.keys.toList()) {
      final sv = saved[key];
      final bv = base[key];
      if (bv is Map<String, dynamic> && sv is Map) {
        for (final ik in bv.keys.toList()) {
          final v = sv[ik];
          if (v != null && v.runtimeType == bv[ik].runtimeType) {
            bv[ik] = v;
          } else if (v is num && bv[ik] is int) {
            bv[ik] = v.toInt();
          }
        }
      } else if (bv is List<String> && sv is List) {
        final out = <String>[];
        for (final n in sv) {
          if (n is String && bv.contains(n) && !out.contains(n)) out.add(n);
        }
        for (final n in bv) {
          if (!out.contains(n)) out.add(n);
        }
        base[key] = out;
      }
    }
    return base;
  }

  Map<String, dynamic> sec(String key) => cfg[key] as Map<String, dynamic>;
  bool flag(String s, String k) => sec(s)[k] == true;
  int num_(String s, String k) => (sec(s)[k] as num).toInt();
  List<String> get order => cfg['order'] as List<String>;

  void put(String s, String k, Object v) => setState(() => sec(s)[k] = v);

  Future<void> _save() async {
    if (saving) return;
    if (widget.pinOnSave) {
      Navigator.of(context).pop(jsonEncode(cfg));
      return;
    }
    setState(() => saving = true);
    try {
      await syncHomeWidget(widget.store);
    } catch (_) {}
    try {
      await _channel.invokeMethod<dynamic>('saveTodayConfig', {
        'id': widget.widgetId,
        'json': jsonEncode(cfg),
      });
    } catch (_) {}
    if (mounted && widget.widgetId <= 0) {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('wcTitle')),
        actions: [
          TextButton(
            onPressed: loaded ? () => setState(() => cfg = todayConfigDefaults()) : null,
            child: Text(tr('wcReset')),
          ),
        ],
      ),
      body: !loaded
          ? const SingleChildScrollView(child: SkeletonList(rows: 8))
          : ListView(
              padding: centeredPagePadding(MediaQuery.sizeOf(context).width, maxWidth: listMaxWidth, base: const EdgeInsets.fromLTRB(16, 8, 16, 24)),
              children: [
                _label(tr('wcPreview')),
                _Preview(store: widget.store, cfg: cfg, items: items),
                const SizedBox(height: 20),
                _label(tr('wcComponents')),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(tr('wcHint'), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
                ),
                ReorderableListView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  onReorder: (from, to) {
                    setState(() {
                      if (to > from) to -= 1;
                      order.insert(to, order.removeAt(from));
                    });
                    HapticFeedback.selectionClick();
                  },
                  children: [
                    for (var i = 0; i < order.length; i++) _componentTile(order[i], i, cs),
                  ],
                ),
                const SizedBox(height: 20),
                _label(tr('wcLook')),
                _lookCard(cs),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: listBoxConstraints(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: saving ? null : () => widget.pinOnSave ? Navigator.of(context).pop() : SystemNavigator.pop(),
                      child: Text(tr('wcCancel')),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: (!loaded || saving) ? null : _save,
                      child: saving
                          ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : Text(tr('wcSave')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
      );

  IconData _iconOf(String name) {
    switch (name) {
      case 'clock':
        return Icons.schedule;
      case 'weather':
        return Icons.wb_sunny_outlined;
      case 'date':
        return Icons.calendar_today_outlined;
      case 'countdown':
        return Icons.hourglass_bottom;
      default:
        return Icons.event_note_outlined;
    }
  }

  String _nameOf(String name) {
    switch (name) {
      case 'clock':
        return tr('wcClock');
      case 'weather':
        return tr('wcWeather');
      case 'date':
        return tr('wcDate');
      case 'countdown':
        return tr('wcCountdown');
      default:
        return tr('wcEvents');
    }
  }

  Widget _componentTile(String name, int index, ColorScheme cs) {
    final on = flag(name, 'on');
    final isOpen = open.contains(name);
    return Card(
      key: ValueKey(name),
      margin: const EdgeInsets.symmetric(vertical: 4),
      elevation: 0,
      color: cs.surfaceContainerHighest.withValues(alpha: on ? 0.9 : 0.45),
      child: Column(
        children: [
          Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  child: Icon(Icons.drag_indicator),
                ),
              ),
              Checkbox(value: on, onChanged: (v) => put(name, 'on', v ?? false)),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => isOpen ? open.remove(name) : open.add(name)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      children: [
                        Icon(_iconOf(name), size: 20, color: on ? cs.primary : cs.onSurfaceVariant),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(_nameOf(name), style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                icon: Icon(isOpen ? Icons.expand_less : Icons.expand_more),
                onPressed: () => setState(() => isOpen ? open.remove(name) : open.add(name)),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: isOpen
                ? Opacity(
                    opacity: on ? 1 : 0.55,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                      child: _options(name, cs),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _check(String s, String k, String labelKey) => CheckboxListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: flag(s, k),
        onChanged: (v) => put(s, k, v ?? false),
        title: Text(tr(labelKey)),
      );

  Widget _stepper(String s, String k, String labelKey, int min, int max) => Row(
        children: [
          Expanded(child: Text(tr(labelKey))),
          IconButton(
            icon: const Icon(Icons.remove_circle_outline),
            onPressed: num_(s, k) > min ? () => put(s, k, num_(s, k) - 1) : null,
          ),
          SizedBox(width: 28, child: Center(child: Text('${num_(s, k)}'))),
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            onPressed: num_(s, k) < max ? () => put(s, k, num_(s, k) + 1) : null,
          ),
        ],
      );

  Widget _options(String name, ColorScheme cs) {
    switch (name) {
      case 'clock':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('wcFormat')),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: '24', label: Text(tr('wcFmt24'))),
                ButtonSegment(value: '12', label: Text(tr('wcFmt12'))),
                ButtonSegment(value: '12a', label: Text(tr('wcFmt12a'))),
              ],
              selected: {sec('clock')['format'] as String},
              onSelectionChanged: (s) => put('clock', 'format', s.first),
            ),
          ),
          _check('clock', 'seconds', 'wcSeconds'),
          Text(tr('wcClockSize')),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 0, label: Text(tr('wcSmall'))),
                ButtonSegment(value: 1, label: Text(tr('wcNormal'))),
                ButtonSegment(value: 2, label: Text(tr('wcLarge'))),
              ],
              selected: {num_('clock', 'size')},
              onSelectionChanged: (s) => put('clock', 'size', s.first),
            ),
          ),
        ]);
      case 'weather':
        final cities = widget.store.weatherCities;
        final current = cities.contains(sec('weather')['city']) ? sec('weather')['city'] as String : '';
        return Column(children: [
          Row(children: [
            Expanded(child: Text(tr('wcCity'))),
            DropdownButton<String>(
              value: current,
              items: [
                DropdownMenuItem(value: '', child: Text(tr('wcCityFirst'))),
                for (final id in cities)
                  if (cityById(id) != null)
                    DropdownMenuItem(
                      value: id,
                      child: Text(lang == Lang.en ? cityById(id)!.nameEn : cityById(id)!.name),
                    ),
              ],
              onChanged: (v) => put('weather', 'city', v ?? ''),
            ),
          ]),
          _check('weather', 'highLow', 'wcHighLow'),
          _check('weather', 'label', 'wcCondition'),
        ]);
      case 'date':
        return Column(children: [
          _check('date', 'bigWeekday', 'wcBigWeekday'),
          _check('date', 'ce', 'wcChristian'),
          _check('date', 'era', 'wcEra'),
          _check('date', 'holiday', 'wcHolidayName'),
        ]);
      case 'countdown':
        return Column(children: [
          _check('countdown', 'holiday', 'wcNextHoliday'),
          _check('countdown', 'sil', 'wcNextSil'),
        ]);
      default:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(tr('wcCategories'), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
          ),
          _check('events', 'holiday', 'wcPublic'),
          _check('events', 'others', 'wcOthers'),
          _check('events', 'sil', 'wcSil'),
          _check('events', 'task', 'wcTask'),
          const Divider(height: 16),
          _stepper('events', 'max', 'wcMax', 1, 8),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(tr('wcDays')),
          ),
          Wrap(spacing: 8, children: [
            for (final d in const [1, 3, 7, 14])
              ChoiceChip(
                label: Text('$d'),
                selected: num_('events', 'days') == d,
                onSelected: (_) => put('events', 'days', d),
              ),
          ]),
          _check('events', 'time', 'wcShowTime'),
          _check('events', 'empty', 'wcEmpty'),
        ]);
    }
  }

  Widget _lookCard(ColorScheme cs) {
    final opacity = num_('look', 'opacity');
    return Card(
      elevation: 0,
      color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${tr('wcOpacity')}: $opacity%'),
            Slider(
              value: opacity.toDouble().clamp(20.0, 100.0),
              min: 20,
              max: 100,
              divisions: 16,
              onChanged: (v) => put('look', 'opacity', v.round()),
            ),
            Text(tr('wcTextSize')),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 0, label: Text(tr('wcSmall'))),
                  ButtonSegment(value: 1, label: Text(tr('wcNormal'))),
                  ButtonSegment(value: 2, label: Text(tr('wcLarge'))),
                ],
                selected: {num_('look', 'size')},
                onSelectionChanged: (s) => put('look', 'size', s.first),
              ),
            ),
            const SizedBox(height: 14),
            Text(tr('wcAlign')),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 'start', icon: const Icon(Icons.format_align_left), label: Text(tr('wcLeft'))),
                  ButtonSegment(value: 'center', icon: const Icon(Icons.format_align_center), label: Text(tr('wcCenter'))),
                  ButtonSegment(value: 'end', icon: const Icon(Icons.format_align_right), label: Text(tr('wcRight'))),
                ],
                selected: {sec('look')['align'] as String},
                onSelectionChanged: (s) => put('look', 'align', s.first),
              ),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: flag('look', 'title'),
              onChanged: (v) => put('look', 'title', v),
              title: Text(tr('wcShowTitle')),
            ),
            Text(tr('wcTap')),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 'today', label: Text(tr('wcTapToday'))),
                  ButtonSegment(value: 'calendar', label: Text(tr('wcTapCalendar'))),
                  ButtonSegment(value: 'events', label: Text(tr('wcTapEvents'))),
                ],
                selected: {sec('look')['tap'] as String},
                onSelectionChanged: (s) => put('look', 'tap', s.first),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.store, required this.cfg, required this.items});

  final AppStore store;
  final Map<String, dynamic> cfg;
  final List<Map<String, String>> items;

  Map<String, dynamic> _s(String k) => cfg[k] as Map<String, dynamic>;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final lang = store.lang;
    final look = _s('look');
    final scale = const [0.85, 1.0, 1.2][(look['size'] as num).toInt().clamp(0, 2)];
    final align = look['align'] == 'center'
        ? CrossAxisAlignment.center
        : look['align'] == 'end'
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start;
    final textAlign = look['align'] == 'center'
        ? TextAlign.center
        : look['align'] == 'end'
            ? TextAlign.end
            : TextAlign.start;
    final alpha = ((look['opacity'] as num).toInt().clamp(10, 100)) / 100;
    final now = DateTime.now();
    final fields = widgetDayFields(now, lang, const []);
    final order = (cfg['order'] as List).cast<String>();

    Text line(String text, double size, Color color, {bool bold = false}) => Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: textAlign,
          style: TextStyle(fontSize: size * scale, color: color, fontWeight: bold ? FontWeight.w700 : null),
        );

    final children = <Widget>[];
    if (look['title'] == true) {
      children.add(line(t(lang, 'appName'), 12, cs.onSurfaceVariant));
    }
    for (final name in order) {
      final s = _s(name);
      if (s['on'] != true) continue;
      switch (name) {
        case 'clock':
          children.add(_PreviewClock(
            format: s['format'] as String,
            seconds: s['seconds'] == true,
            size: 34 * scale * const [0.75, 1.0, 1.3][(s['size'] as num).toInt().clamp(0, 2)],
            color: cs.primary,
            align: textAlign,
          ));
        case 'weather':
          final cities = store.weatherCities;
          final id = cities.contains(s['city']) ? s['city'] as String : (cities.isEmpty ? '' : cities.first);
          final city = id.isEmpty ? null : cityById(id);
          final name0 = city == null ? '' : (lang == Lang.en ? city.nameEn : city.name);
          children.add(Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              mainAxisAlignment: align == CrossAxisAlignment.center
                  ? MainAxisAlignment.center
                  : align == CrossAxisAlignment.end
                      ? MainAxisAlignment.end
                      : MainAxisAlignment.start,
              children: [
                Icon(Icons.wb_sunny_outlined, size: 30 * scale, color: cs.primary),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s['highLow'] == true ? '32°   34°/26°' : '32°',
                        style: TextStyle(fontSize: 20 * scale, fontWeight: FontWeight.w700, color: cs.onSurface),
                      ),
                      Text(
                        [name0, if (s['label'] == true) '${t(lang, 'wcSampleWeather')}']
                            .where((e) => e.isNotEmpty)
                            .join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12 * scale, color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ));
        case 'date':
          final pub = fields['hkind'] == 'public';
          final holidayColor = pub ? publicHolidayFill : (dark ? religiousColorOnDark : religiousColor);
          final era = lang == Lang.en ? 'CE' : 'គ.ស';
          var ce = fields['gregorian'] ?? '';
          if (!ce.contains(era) && !ce.contains('CE')) ce = '$ce $era';
          final big = s['bigWeekday'] == true;
          final weekdayStart = RegExp(r'^(ថ្ងៃ(អាទិត្យ|ចន្ទ|អង្គារ|ពុធ|ព្រហស្បតិ៍|សុក្រ|សៅរ៍)|Sunday|Monday|Tuesday|Wednesday|Thursday|Friday|Saturday),?\s+');
          String trimmed(String text) => big ? text.replaceFirst(weekdayStart, '') : text;
          children.add(Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: align,
              children: [
                if (big) line(fields['weekday'] ?? '', 24, cs.primary, bold: true),
                if (s['ce'] == true) line(trimmed(ce), 12, cs.onSurface),
                if (s['era'] == true) line(trimmed(fields['lunar'] ?? ''), 12, cs.onSurfaceVariant),
                if (s['holiday'] == true && (fields['holiday'] ?? '').isNotEmpty)
                  line(fields['holiday']!, 12, holidayColor, bold: true),
              ],
            ),
          ));
        case 'countdown':
          final todayKey = isoOf(DateTime(now.year, now.month, now.day));
          final holidays = upcomingHolidays(HolidayType.public).where((h) => h['d']!.compareTo(todayKey) > 0);
          final silDays = upcomingSilDates().where((d) => d.compareTo(todayKey) > 0);
          String left(String iso) {
            final d = fromIso(iso);
            final days = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
            return lang == Lang.en ? 'in $days d' : '${khmerNum(days)} ថ្ងៃទៀត';
          }
          children.add(Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: align,
              children: [
                if (s['holiday'] == true && holidays.isNotEmpty)
                  line('${holidays.first[lang == Lang.en ? 'en' : 'km']} · ${left(holidays.first['d']!)}', 12, cs.onSurface),
                if (s['sil'] == true && silDays.isNotEmpty)
                  line('${t(lang, 'wcNextSil')} · ${left(silDays.first)}', 12, cs.onSurface),
              ],
            ),
          ));
        default:
          children.add(Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _previewEvents(s, lang, cs, dark, scale),
          ));
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: alpha),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(crossAxisAlignment: align, mainAxisSize: MainAxisSize.min, children: children),
    );
  }

  Widget _previewEvents(Map<String, dynamic> s, Lang lang, ColorScheme cs, bool dark, double scale) {
    final allowed = <String>{
      if (s['holiday'] == true) 'public',
      if (s['others'] == true) 'other',
      if (s['sil'] == true) 'sil',
      if (s['task'] == true) 'task',
    };
    final today = DateTime.now();
    final last = DateTime(today.year, today.month, today.day + (s['days'] as num).toInt() - 1);
    String iso(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final from = iso(today);
    final to = iso(last);
    final rows = items.where((e) => allowed.contains(e['k']) && e['d']!.compareTo(from) >= 0 && e['d']!.compareTo(to) <= 0).toList()
      ..sort((a, b) {
        final c = a['d']!.compareTo(b['d']!);
        return c != 0 ? c : (a['tm'] ?? '').compareTo(b['tm'] ?? '');
      });
    final shown = rows.take((s['max'] as num).toInt()).toList();
    if (shown.isEmpty) {
      return s['empty'] == true
          ? Text(t(lang, 'wcNoEvents'), style: TextStyle(fontSize: 12 * scale, color: cs.onSurfaceVariant))
          : const SizedBox.shrink();
    }
    Color dot(String? k) => k == 'public'
        ? publicHolidayFill
        : k == 'other'
            ? (dark ? religiousColorOnDark : religiousColor)
            : k == 'sil'
                ? cs.onSurfaceVariant
                : cs.primary;
    return Column(
      children: [
        for (final e in shown)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                Icon(Icons.circle, size: 8, color: dot(e['k'])),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(e['t'] ?? '',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12 * scale, color: cs.onSurface)),
                ),
                Text(
                  [
                    if (e['d'] != from) e['d']!.substring(5),
                    if (s['time'] == true && (e['tm'] ?? '').isNotEmpty) e['tm']!,
                  ].join(' '),
                  style: TextStyle(fontSize: 11 * scale, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PreviewClock extends StatefulWidget {
  const _PreviewClock({
    required this.format,
    required this.seconds,
    required this.size,
    required this.color,
    required this.align,
  });

  final String format;
  final bool seconds;
  final double size;
  final Color color;
  final TextAlign align;

  @override
  State<_PreviewClock> createState() => _PreviewClockState();
}

class _PreviewClockState extends State<_PreviewClock> {
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final h24 = widget.format == '24';
    final h = h24 ? n.hour : (n.hour % 12 == 0 ? 12 : n.hour % 12);
    var text = '${h24 ? two(h) : '$h'}:${two(n.minute)}';
    if (widget.seconds) text += ':${two(n.second)}';
    if (widget.format == '12a') text += n.hour < 12 ? ' AM' : ' PM';
    return SizedBox(
      width: double.infinity,
      child: Text(
        text,
        textAlign: widget.align,
        style: TextStyle(fontSize: widget.size, fontWeight: FontWeight.w700, color: widget.color),
      ),
    );
  }
}
