import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../custom_components/slide_snackbar.dart';
import '../haptics.dart';
import '../home_screen.dart';
import '../i18n.dart';
import '../location.dart';
import '../net.dart';
import '../permissions.dart';
import '../phone_calendar.dart';
import '../reminders.dart';
import '../store.dart';
import '../theme.dart';
import '../weather.dart';
import '../widgets/overlay_page.dart';
import '../widgets/package_downloads.dart';
import '../widgets/scheme_chips.dart';
import '../widgets/segmented_list.dart';
import 'more.dart';
import 'more/phone_calendar_page.dart';
import 'weather/add_city_sheet.dart';

class _Step {
  const _Step(this.id, this.icon, this.name, this.what);
  final String id;
  final IconData icon;
  final String name;
  final String what;
}

List<_Step> _stepsFor(Lang lang) => [
      if (kIsWeb) _Step('install', Icons.install_mobile, t(lang, 'setupInstallTitle'), t(lang, 'nativeAppSub')),
      _Step('notify', Icons.notifications_outlined, t(lang, 'setupNotifyName'), t(lang, 'setupNotifyWhat')),
      if (phoneCalendarSupported)
        _Step('calendar', Icons.calendar_month_outlined, t(lang, 'phoneCalTitle'), t(lang, 'setupCalendarWhat')),
      if (!kIsWeb) _Step('background', Icons.sync, t(lang, 'setupBackgroundName'), t(lang, 'setupBackgroundWhat')),
      if (!kIsWeb && defaultTargetPlatform != TargetPlatform.iOS)
        _Step('auto', Icons.rocket_launch_outlined, t(lang, 'setupAutoName'), t(lang, isAndroidApp ? 'setupAutoWhat' : 'setupAutoWhatDesktop')),
      _Step('location', Icons.location_on_outlined, t(lang, 'setupLocationName'), t(lang, 'setupLocationWhat')),
      _Step('look', Icons.palette_outlined, t(lang, 'setupLookName'), t(lang, 'setupLookWhat')),
      _Step('sound', Icons.volume_up_outlined, soundsAndVibrationTitle(lang), soundsAndVibrationSub(lang)),
      _Step('updates', Icons.system_update_outlined, t(lang, 'setupUpdatesName'), t(lang, 'setupUpdatesWhat')),
      if (canPinHomeWidget) _Step('widget', Icons.widgets_outlined, t(lang, 'homeWidget'), t(lang, 'setupWidgetWhat')),
    ];

class SetupPage extends StatefulWidget {
  const SetupPage({super.key, required this.store, this.stage = 0});
  final AppStore store;
  final int stage;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  int direction = 1;
  int? _openedStage;

  int get stage => widget.stage;

  String get page {
    final path = _path;
    final i = stage < 0 ? 0 : (stage > path.length - 1 ? path.length - 1 : stage);
    return path[i];
  }

  bool get fromSummary => _openedStage != null && stage == _openedStage;

  @override
  void didUpdateWidget(covariant SetupPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.stage != oldWidget.stage) direction = widget.stage >= oldWidget.stage ? 1 : -1;
  }
  bool busy = false;
  bool finished = false;
  int holidays = 0;

  AppStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStore);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStore);
    super.dispose();
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  List<String> get _path => ['language', for (final s in _stepsFor(store.lang)) s.id, 'done'];

  void _go(int to) {
    final last = _path.length - 1;
    final target = to < 0 ? 0 : (to > last ? last : to);
    if (target == stage) return;
    context.go('/get-started?stage=$target');
  }

  void _move(int by) {
    if (fromSummary) {
      _go(_path.length - 1);
      return;
    }
    _go(stage + by);
  }

  void _open(String id) {
    final index = _path.indexOf(id);
    if (index < 0) return;
    _openedStage = index;
    _go(index);
  }

  Future<void> _run(Future<void> Function() job) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await job();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _setNotify(bool v) => _run(() async {
        if (!v) {
          store.setNotifyOn(false);
          await cancelAllReminders();
          await syncHomeWidget(store);
          return;
        }
        await requestNotifications(store);
        if (!mounted) return;
        if (!store.notifyOn && await promptIfDenied(store, context: context, kind: 'notify', allowed: notificationsAllowed)) {
          await requestNotifications(store);
        }
        if (mounted) showPermSnack(context, store.lang, 'notify', store.notifyOn);
      });

  Future<void> _setBackground(bool v) => _run(() async {
        if (!v) {
          await stopBackground(store);
          return;
        }
        await requestBackground(store, context: context);
        if (!mounted) return;
        if (!store.backgroundOn && await promptIfDenied(store, context: context, kind: 'background', allowed: backgroundAllowed)) {
          if (!mounted) return;
          await requestBackground(store, context: context);
        }
        if (mounted) showPermSnack(context, store.lang, 'background', store.backgroundOn);
      });

  Future<void> _setAuto(bool v) => _run(() async {
        if (!v) {
          await stopAutoLaunch(store);
          return;
        }
        await requestAutoLaunch(store, context: context);
        if (!mounted) return;
        if (!store.autoLaunchOn && !isAndroidApp && await promptIfDenied(store, context: context, kind: 'auto', allowed: autoLaunchAllowed)) {
          if (!mounted) return;
          await requestAutoLaunch(store, context: context);
        }
        if (mounted) showPermSnack(context, store.lang, 'auto', store.autoLaunchOn);
      });

  Future<void> _setLocation(bool v) => _run(() async {
        if (!v) {
          store.setLocationOn(false);
          return;
        }
        var result = await requestLocationPerm(store);
        if (!mounted) return;
        if (!store.locationOn && await promptIfDenied(store, context: context, kind: 'location', allowed: locationAllowed)) {
          result = await requestLocationPerm(store);
        }
        if (mounted) showGpsSnack(context, store.lang, store.locationOn ? result : GpsResult.denied);
      });

  Future<void> _setCalendar(bool v) => _run(() => togglePhoneCalendar(context, store, v));

  Future<void> _addHolidays() => _run(() async {
        if (!await ensureCalendar(context, store) || !mounted) return;
        final added = await addHolidaysToPhone(store.lang);
        if (!mounted) return;
        setState(() => holidays = added);
        SlideSnackBar.show(
          context,
          message: added > 0 ? '${t(store.lang, 'phoneHolidayCount')} $added' : t(store.lang, 'phoneFailed'),
          behavior: SnackBarBehavior.floating,
        );
      });

  void _enterCalendar() {
    store.setSetupDone(true);
    context.go('/calendar');
  }

  Future<void> _finish() => _run(() async {
        await keepOnlyGranted(store);
        if (!mounted) return;
        if (MediaQuery.disableAnimationsOf(context)) {
          _enterCalendar();
          return;
        }
        setState(() => finished = true);
        _showFinishOverlay();
      });

  void _showFinishOverlay() {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      _enterCalendar();
      return;
    }
    final theme = Theme.of(context);
    final ui = store.lang;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Theme(
        data: theme,
        child: _FinishOverlay(
          title: t(ui, 'setupDoneTitle'),
          sub: t(ui, 'setupDoneSub'),
          onEnter: () {
            if (mounted) _enterCalendar();
          },
          onDone: () {
            entry.remove();
            entry.dispose();
          },
        ),
      ),
    );
    overlay.insert(entry);
  }

  bool? _enabled(String id) => switch (id) {
        'notify' => store.notifyOn,
        'calendar' => store.phoneCalOn,
        'background' => store.backgroundOn,
        'auto' => store.autoLaunchOn,
        'location' => store.locationOn || store.weatherCities.isNotEmpty,
        'updates' => store.remindUpdates,
        _ => null,
      };

  String _cityNames(Lang lang) => [
        for (final id in store.weatherCities)
          if (cityById(id) case final city?) lang == Lang.km ? city.name : city.nameEn,
      ].join(', ');

  String _themeName(Lang lang) => t(lang, store.theme == 'light' ? 'modeLight' : store.theme == 'dark' ? 'modeDark' : 'modeSystem');

  String _status(_Step step, Lang lang) {
    final on = _enabled(step.id);
    switch (step.id) {
      case 'location':
        final names = _cityNames(lang);
        if (names.isNotEmpty) return names;
      case 'look':
        return '${_themeName(lang)} · ${weekdaysFull(lang)[store.weekStartsOn]}';
      case 'sound':
        return hapticsSupported ? '${hapticsTitle(lang)}: ${hapticsModeLabel(lang, Haptics.instance.mode)}' : t(lang, 'wheelPickerSound');
      case 'widget':
        return t(lang, 'setupOptional');
    }
    return t(lang, on == true ? 'setupOn' : 'setupOff');
  }

  Widget _switch(IconData icon, String title, bool value, ValueChanged<bool> onChanged, {String? subtitle}) => SwitchListTile(
        secondary: Icon(icon),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle),
        value: value,
        onChanged: busy ? null : onChanged,
      );

  Widget _group(List<Widget> children) => SegmentedGroup(filled: false, children: [for (var i = 0; i < children.length; i++) _Rise(index: i, child: children[i])]);

  Widget _inset(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: child);

  Widget _heading(BuildContext context, IconData icon, String title, String? sub) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return _inset(Column(
      children: [
        const SizedBox(height: 8),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0.3, end: 1),
          duration: const Duration(milliseconds: 550),
          curve: Curves.easeOutBack,
          builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
          child: CircleAvatar(radius: 34, backgroundColor: cs.primaryContainer, child: Icon(icon, size: 34, color: cs.onPrimaryContainer)),
        ),
        const SizedBox(height: 14),
        Text(title, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
        if (sub != null) ...[
          const SizedBox(height: 8),
          Text(sub, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, height: 1.5)),
        ],
        const SizedBox(height: 18),
      ],
    ));
  }

  List<Widget> _stepBody(BuildContext context, _Step step, Lang ui) => [
        _heading(context, step.icon, step.name, step.what),
        ..._controls(context, step.id, ui),
      ];

  List<Widget> _controls(BuildContext context, String id, Lang ui) {
    switch (id) {
      case 'install':
        return [
          ValueListenableBuilder<bool>(
            valueListenable: NetStatus.online,
            builder: (context, online, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _group([
                  SegmentedTile(
                    leading: const Icon(Icons.install_mobile),
                    title: t(ui, 'exportBrowser'),
                    subtitle: t(ui, 'exportBrowserSub'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openBrowserInstall(context, store: store, lang: ui),
                  ),
                ]),
                const SizedBox(height: 10),
                _inset(PackageDownloads(lang: ui, online: online, compact: true, filled: false)),
              ],
            ),
          ),
        ];
      case 'notify':
        return [
          _group([_switch(Icons.notifications_active_outlined, t(ui, 'setupAllowNotify'), store.notifyOn, _setNotify, subtitle: t(ui, 'permNotifySub'))]),
          const SizedBox(height: 12),
          AnimatedSize(
            duration: _turn(context),
            curve: Curves.easeInOutCubic,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: double.infinity,
              child: store.notifyOn
                  ? _group([
                      _switch(Icons.wb_sunny_outlined, t(ui, 'remindDaily'), store.notifyDaily, store.setNotifyDaily, subtitle: t(ui, 'remindDailySub')),
                      _switch(Icons.flag_outlined, t(ui, 'remindPublic'), store.notifyPublic, store.setNotifyPublic, subtitle: t(ui, 'remindPublicSub')),
                      _switch(Icons.event_outlined, t(ui, 'remindOthers'), store.notifyOthers, store.setNotifyOthers, subtitle: t(ui, 'remindOthersSub')),
                      _switch(Icons.brightness_2_outlined, t(ui, 'remindSil'), store.notifySil, store.setNotifySil, subtitle: t(ui, 'remindSilSub')),
                      _switch(Icons.task_alt, t(ui, 'remindTasks'), store.notifyTasks, store.setNotifyTasks, subtitle: t(ui, 'remindTasksSub')),
                      _switch(Icons.event_available_outlined, t(ui, 'remindTomorrow'), store.notifyTomorrow, store.setNotifyTomorrow, subtitle: t(ui, 'remindTomorrowSub')),
                    ])
                  : null,
            ),
          ),
        ];
      case 'calendar':
        return [
          _group([
            _switch(Icons.visibility_outlined, t(ui, 'phoneShow'), store.phoneCalOn, _setCalendar, subtitle: t(ui, 'phoneShowSub')),
            if (store.phoneCalOn) _switch(Icons.widgets_outlined, t(ui, 'phoneInWidget'), store.phoneInWidget, (v) => store.setPhonePrefs(inWidget: v)),
            if (store.phoneCalOn)
              _switch(Icons.wb_sunny_outlined, t(ui, 'phoneInReminder'), store.phoneInReminder, (v) => store.setPhonePrefs(inReminder: v), subtitle: t(ui, 'phoneInReminderSub')),
          ]),
          const SizedBox(height: 12),
          Center(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(shape: const RoundedRectangleBorder()),
              onPressed: busy ? null : _addHolidays,
              icon: Icon(holidays > 0 ? Icons.check : Icons.event_available_outlined),
              label: Text(t(ui, 'phoneHolidayAdd')),
            ),
          ),
          const SizedBox(height: 6),
          _inset(Text(t(ui, 'phoneHolidayAddSub'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall)),
        ];
      case 'background':
        return [
          _group([_switch(Icons.sync, t(ui, 'setupAllowBackground'), store.backgroundOn, _setBackground, subtitle: t(ui, 'permBackgroundSub'))]),
        ];
      case 'auto':
        return [
          _group([_switch(Icons.rocket_launch_outlined, t(ui, 'setupAllowAutoLaunch'), store.autoLaunchOn, _setAuto, subtitle: t(ui, 'autoLaunchSub'))]),
        ];
      case 'location':
        return [
          _group([
            _switch(Icons.my_location, t(ui, 'setupAllowGps'), store.locationOn, _setLocation, subtitle: t(ui, 'permLocationSub')),
            for (final id in store.weatherCities)
              if (cityById(id) case final city?)
                SegmentedTile(
                  leading: const Icon(Icons.location_city),
                  title: ui == Lang.km ? city.name : city.nameEn,
                  trailing: IconButton(
                    tooltip: t(ui, 'delete'),
                    icon: const Icon(Icons.close),
                    onPressed: busy
                        ? null
                        : () {
                            final name = ui == Lang.km ? city.name : city.nameEn;
                            store.removeWeatherCity(id);
                            SlideSnackBar.show(
                              context,
                              message: t(ui, 'cityRemoved').replaceAll('{name}', name),
                              behavior: SnackBarBehavior.floating,
                            );
                          },
                  ),
                ),
            SegmentedTile(
              leading: const Icon(Icons.add_location_alt_outlined),
              title: t(ui, 'addCity'),
              trailing: const Icon(Icons.add),
              onTap: busy ? null : () => showAddCitySheet(context, store: store, onAdded: () {}),
            ),
          ]),
        ];
      case 'look':
        final days = weekdaysFull(ui);
        return [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 'light', label: Text(t(ui, 'modeLight'))),
                ButtonSegment(value: 'dark', label: Text(t(ui, 'modeDark'))),
                ButtonSegment(value: 'system', label: Text(t(ui, 'modeSystem'))),
              ],
              selected: {store.theme},
              onSelectionChanged: (s) => store.setTheme(s.first),
            ),
          ),
          const SizedBox(height: 12),
          _group([_switch(Icons.wallpaper, t(ui, 'dynamicColor'), store.dynamicColor, store.setDynamicColor, subtitle: t(ui, 'dynamicColorSub'))]),
          const SizedBox(height: 12),
          IgnorePointer(
            ignoring: store.dynamicColor,
            child: Opacity(opacity: store.dynamicColor ? 0.38 : 1, child: SchemeChipScroller(store: store)),
          ),
          const SizedBox(height: 18),
          Text(t(ui, 'weekStartsOn'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [for (final d in const [6, 0, 1]) ButtonSegment(value: d, label: Text(days[d]))],
              selected: {store.weekStartsOn},
              onSelectionChanged: (s) => store.setWeekStartsOn(s.first),
            ),
          ),
        ];
      case 'sound':
        return [
          _group([
            FutureBuilder<String>(
              future: wheelSoundLabel(store),
              builder: (context, snapshot) => SegmentedTile(
                leading: const Icon(Icons.music_note_outlined),
                title: t(ui, 'wheelPickerSound'),
                subtitle: snapshot.data ?? '',
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showWheelSoundDialog(context, store),
              ),
            ),
            if (hapticsSupported)
              SegmentedTile(
                leading: const Icon(Icons.vibration),
                title: hapticsTitle(ui),
                subtitle: hapticsModeLabel(ui, Haptics.instance.mode),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await showHapticsDialog(context, store);
                  if (mounted) setState(() {});
                },
              ),
          ]),
        ];
      case 'updates':
        return [
          _group([_switch(Icons.system_update_outlined, t(ui, 'remindUpdates'), store.remindUpdates, store.setRemindUpdates, subtitle: t(ui, 'remindUpdatesSub'))]),
        ];
      case 'widget':
        return [
          Center(
            child: FilledButton.tonalIcon(
              onPressed: busy ? null : () => pickHomeWidget(context, store),
              icon: const Icon(Icons.add_to_home_screen),
              label: Text(t(ui, 'setupWidgetAdd')),
            ),
          ),
        ];
    }
    return const [];
  }

  List<Widget> _done(BuildContext context, Lang ui) {
    final cs = Theme.of(context).colorScheme;
    return [
      _heading(context, Icons.check, t(ui, 'setupDoneTitle'), t(ui, 'setupDoneSub')),
      _group([
        SegmentedTile(
          leading: const Icon(Icons.translate),
          title: t(ui, 'language'),
          subtitle: store.langPref == 'auto' ? t(ui, 'langAuto') : (store.langPref == 'km' ? 'ខ្មែរ' : 'English'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _open('language'),
        ),
        for (final s in _stepsFor(ui))
          if (s.id != 'install')
            SegmentedTile(
              leading: Icon(s.icon),
              title: s.name,
              subtitle: _status(s, ui),
              trailing: switch (_enabled(s.id)) {
                true => Icon(Icons.check_circle, color: cs.primary),
                false => Icon(Icons.remove_circle_outline, color: cs.outline),
                null => const Icon(Icons.chevron_right),
              },
              onTap: () => _open(s.id),
            ),
      ]),
    ];
  }

  Duration _turn(BuildContext context) => MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 380);

  Widget _progress(BuildContext context, Lang ui) {
    final cs = Theme.of(context).colorScheme;
    final steps = _stepsFor(ui);
    final at = steps.indexWhere((s) => s.id == page);
    final turn = _turn(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(t(ui, 'appName'), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700))),
            if (at >= 0 && !fromSummary) Text('${t(ui, 'setupStep')} ${at + 1} / ${steps.length}', style: TextStyle(color: cs.onSurfaceVariant)),
          ],
        ),
        const SizedBox(height: 10),
        AnimatedSize(
          duration: turn,
          curve: Curves.easeOutCubic,
          child: at < 0 || fromSummary
              ? const SizedBox(width: double.infinity)
              : Row(
                  children: [
                    for (var i = 0; i < steps.length; i++)
                      Expanded(
                        child: Container(
                          height: 4,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          alignment: AlignmentDirectional.centerStart,
                          decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(2)),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(end: i <= at ? 1 : 0),
                            duration: turn,
                            curve: Curves.easeOutCubic,
                            builder: (context, filled, _) => FractionallySizedBox(
                              widthFactor: filled,
                              heightFactor: 1,
                              child: DecoratedBox(decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(2))),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _footer(Lang ui) {
    if (page == 'language' || fromSummary) {
      return FilledButton(onPressed: busy ? null : () => _move(1), child: Text(t(ui, fromSummary ? 'ok' : 'setupNext')));
    }
    final label = page == 'done'
        ? t(ui, 'setupFinish')
        : t(ui, page != 'updates' && _enabled(page) == false ? 'setupSkipStep' : 'setupNext');
    return Row(
      children: [
        Expanded(child: OutlinedButton(onPressed: busy ? null : () => _move(-1), child: Text(t(ui, 'setupBack')))),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton(
            onPressed: busy ? null : () => page == 'done' ? _finish() : _move(1),
            child: AnimatedSwitcher(duration: _turn(context), child: Text(label, key: ValueKey(label))),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ui = store.lang;
    final List<Widget> body;
    if (page == 'language') {
      body = [
        _heading(context, Icons.translate, t(ui, 'languageTitle'), t(ui, 'welcome')),
        _Rise(index: 1, child: LangRadios(store: store, uiLang: ui)),
      ];
    } else if (page == 'done') {
      body = _done(context, ui);
    } else {
      final step = _stepsFor(ui).where((s) => s.id == page).firstOrNull;
      body = step == null ? const [] : _stepBody(context, step, ui);
    }
    return PopScope(
      canPop: !finished && page == 'language' && !fromSummary,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy && !finished) _move(-1);
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: listMaxWidth + 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 16, 8, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _inset(_progress(context, ui)),
                    Expanded(
                      child: ClipRect(
                        child: AnimatedSwitcher(
                          duration: _turn(context),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
                          transitionBuilder: (child, animation) {
                            final entering = child.key == ValueKey(page);
                            final from = Offset((entering ? 0.3 : -0.3) * direction, 0);
                            return IgnorePointer(
                              ignoring: !entering,
                              child: FadeTransition(
                                opacity: animation,
                                child: SlideTransition(position: Tween<Offset>(begin: from, end: Offset.zero).animate(animation), child: child),
                              ),
                            );
                          },
                          child: ListView(
                            key: ValueKey(page),
                            primary: false,
                            padding: const EdgeInsets.only(top: 8, bottom: 16),
                            children: body,
                          ),
                        ),
                      ),
                    ),
                    if (busy)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3))),
                      ),
                    _inset(_footer(ui)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Rise extends StatelessWidget {
  const _Rise({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final wait = 120 + 60 * index;
    final total = wait + 320;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(wait / total, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (context, shown, child) => Opacity(
        opacity: shown,
        child: Transform.translate(offset: Offset(0, 20 * (1 - shown)), child: child),
      ),
    );
  }
}

class _FinishOverlay extends StatefulWidget {
  const _FinishOverlay({required this.title, required this.sub, required this.onEnter, required this.onDone});
  final String title;
  final String sub;
  final VoidCallback onEnter;
  final VoidCallback onDone;

  @override
  State<_FinishOverlay> createState() => _FinishOverlayState();
}

class _FinishOverlayState extends State<_FinishOverlay> with SingleTickerProviderStateMixin {
  static const double _enterAt = 0.62;
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 2000));
  bool _entered = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_tick);
    _controller.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  void _tick() {
    if (_entered || _controller.value < _enterAt) return;
    _entered = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onEnter());
  }

  @override
  void dispose() {
    _controller.removeListener(_tick);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tint = Color.alphaBlend(cs.primary.withValues(alpha: 0.16), theme.scaffoldBackgroundColor);
    return Material(
      type: MaterialType.transparency,
      child: AbsorbPointer(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final v = _controller.value;
            final cover = Curves.easeInOut.transform(const Interval(0, 0.24).transform(v));
            final uncover = Curves.easeInOutCubic.transform(const Interval(0.76, 1).transform(v));
            final pop = Curves.easeOutBack.transform(const Interval(0.10, 0.40).transform(v));
            final popShown = const Interval(0.10, 0.25).transform(v);
            final text = Curves.easeOutCubic.transform(const Interval(0.28, 0.55).transform(v));
            final leave = Curves.easeIn.transform(const Interval(0.72, 0.92).transform(v));
            return Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: tint.withValues(alpha: cover * (1 - uncover))),
                Opacity(
                  opacity: 1 - leave,
                  child: Transform.scale(
                    scale: 1 - 0.06 * leave,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Opacity(
                            opacity: popShown,
                            child: Transform.scale(
                              scale: 0.4 + 0.6 * pop,
                              child: CircleAvatar(
                                radius: 44,
                                backgroundColor: cs.primary,
                                child: Icon(Icons.check, size: 48, color: cs.onPrimary),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Opacity(
                            opacity: text,
                            child: Transform.translate(
                              offset: Offset(0, 14 * (1 - text)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 32),
                                child: Column(
                                  children: [
                                    Text(widget.title, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
                                    const SizedBox(height: 8),
                                    Text(widget.sub, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
                                  ],
                                ),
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
          },
        ),
      ),
    );
  }
}
