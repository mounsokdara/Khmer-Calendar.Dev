import 'dart:math' as math;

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
import '../preload.dart';
import '../reminders.dart';
import '../store.dart';
import '../theme.dart';
import '../weather.dart';
import '../widgets/scale_open.dart';
import '../widgets/overlay_page.dart';
import '../widgets/package_downloads.dart';
import '../widgets/scheme_chips.dart';
import '../widgets/segmented_list.dart';
import 'more.dart';
import 'more/phone_calendar_page.dart';
import 'splash.dart';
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
    if (page == 'done' && oldWidget.stage != widget.stage) {
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _syncBeforeSummary(); });
    }
  }
  bool busy = false;
  bool finished = false;
  bool _calendarPerm = false;
  int holidays = 0;
  BuildContext? _iconSpot;
  BuildContext? _titleSpot;
  BuildContext? _subSpot;

  AppStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStore);
    _calendarPerm = widget.store.phoneCalOn;
    if (phoneCalendarSupported && _calendarPerm) {
      calendarAllowed().then((allowed) {
        if (mounted && !allowed) setState(() => _calendarPerm = false);
      });
    }
    if (page == 'done') WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _syncBeforeSummary(); });
  }

  /// Re-checks OS permissions (calendar included) so a toggle revoked outside
  /// the wizard reads correctly on the summary page, instead of only being
  /// caught silently in [_finish].
  Future<void> _syncBeforeSummary() => _run(() async {
        await keepOnlyGranted(store);
        if (phoneCalendarSupported && _calendarPerm && !await calendarAllowed() && mounted) {
          setState(() => _calendarPerm = false);
        }
      });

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

  Future<void> _setCalendarPerm(bool v) => _run(() async {
        if (!v) {
          setState(() => _calendarPerm = false);
          store.setPhonePrefs(on: false);
          await refreshPhoneEvents(store);
          return;
        }
        final ok = await ensureCalendar(context, store);
        if (!mounted) return;
        if (ok) {
          setState(() => _calendarPerm = true);
          store.setPhonePrefs(on: true);
          await refreshPhoneEvents(store);
        }
        if (mounted) showPermSnack(context, store.lang, 'calendar', ok);
      });

  Future<void> _setShowPhoneEvents(bool v) => _run(() async {
        await togglePhoneCalendar(context, store, v);
        if (mounted && v && store.phoneCalOn) setState(() => _calendarPerm = true);
      });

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
    Rect? spot(BuildContext? at) {
      if (at == null || !at.mounted) return null;
      final box = at.findRenderObject();
      return box is RenderBox && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
    }

    final icon = spot(_iconSpot);
    final title = spot(_titleSpot);
    final sub = spot(_subSpot);
    if (icon == null || title == null || sub == null) {
      _enterCalendar();
      return;
    }
    setState(() => finished = true);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Theme(
        data: theme,
        child: _FinishOverlay(
          store: store,
          oldTitle: t(ui, 'setupReadyTitle'),
          oldSub: t(ui, 'setupReadySub'),
          title: t(ui, 'setupDoneTitle'),
          sub: t(ui, 'setupDoneSub'),
          iconFrom: icon,
          titleFrom: title,
          subFrom: sub,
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
        'calendar' => _calendarPerm || store.phoneCalOn,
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

  Widget _group(List<Widget> children) => SegmentedGroup(filled: false, children: [for (var i = 0; i < children.length; i++) _Rise(index: i, direction: direction, child: children[i])]);

  /// Grows and fades [child] in when [open], and shrinks it away when closed.
  Widget _expand(bool open, Widget child) => TweenAnimationBuilder<double>(
        tween: Tween<double>(end: open ? 1 : 0),
        duration: _turn(context),
        curve: Curves.easeInOutCubic,
        child: child,
        builder: (context, shown, child) => !open && shown == 0
            ? const SizedBox(width: double.infinity)
            : IgnorePointer(
                ignoring: !open,
                child: ClipRect(
                  child: Align(alignment: Alignment.topCenter, heightFactor: shown, child: Opacity(opacity: shown, child: child)),
                ),
              ),
      );

  Widget _away(double y, Widget child) => AnimatedSlide(
        offset: Offset(0, finished ? y : 0),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInCubic,
        child: child,
      );

  Widget _inset(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: child);

  Widget _heading(BuildContext context, IconData icon, String title, String? sub) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hero = icon == Icons.check;
    Widget mark(void Function(BuildContext) keep, Widget child) => !hero
        ? child
        : Visibility(
            visible: !finished,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: Builder(builder: (at) {
              keep(at);
              return child;
            }),
          );
    return _inset(Column(
      children: [
        const SizedBox(height: 8),
        mark((at) => _iconSpot = at, TweenAnimationBuilder<double>(
          tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0.3, end: 1),
          duration: const Duration(milliseconds: 550),
          curve: Curves.easeOutBack,
          builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
          child: CircleAvatar(radius: 34, backgroundColor: cs.primaryContainer, child: Icon(icon, size: 34, color: cs.onPrimaryContainer)),
        )),
        const SizedBox(height: 14),
        mark((at) => _titleSpot = at, Text(title, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center)),
        if (sub != null) ...[
          const SizedBox(height: 8),
          mark((at) => _subSpot = at, Text(sub, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, height: 1.5))),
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
          _expand(
            store.notifyOn,
            _group([
              _switch(Icons.wb_sunny_outlined, t(ui, 'remindDaily'), store.notifyDaily, store.setNotifyDaily, subtitle: t(ui, 'remindDailySub')),
              _switch(Icons.flag_outlined, t(ui, 'remindPublic'), store.notifyPublic, store.setNotifyPublic, subtitle: t(ui, 'remindPublicSub')),
              _switch(Icons.event_outlined, t(ui, 'remindOthers'), store.notifyOthers, store.setNotifyOthers, subtitle: t(ui, 'remindOthersSub')),
              _switch(Icons.brightness_2_outlined, t(ui, 'remindSil'), store.notifySil, store.setNotifySil, subtitle: t(ui, 'remindSilSub')),
              _switch(Icons.task_alt, t(ui, 'remindTasks'), store.notifyTasks, store.setNotifyTasks, subtitle: t(ui, 'remindTasksSub')),
              _switch(Icons.event_available_outlined, t(ui, 'remindTomorrow'), store.notifyTomorrow, store.setNotifyTomorrow, subtitle: t(ui, 'remindTomorrowSub')),
            ]),
          ),
        ];
      case 'calendar':
        return [
          _group([
            _switch(Icons.calendar_month_outlined, t(ui, 'setupAllowCalendar'), _calendarPerm, _setCalendarPerm, subtitle: t(ui, 'permCalendarSub')),
          ]),
          _expand(
            _calendarPerm,
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                children: [
                  _group([
                    _switch(Icons.visibility_outlined, t(ui, 'phoneShow'), store.phoneCalOn, _setShowPhoneEvents, subtitle: t(ui, 'phoneShowSub')),
                    if (store.phoneCalOn) ...[
                      _switch(Icons.widgets_outlined, t(ui, 'phoneInWidget'), store.phoneInWidget, (v) => store.setPhonePrefs(inWidget: v)),
                      _switch(Icons.wb_sunny_outlined, t(ui, 'phoneInReminder'), store.phoneInReminder, (v) => store.setPhonePrefs(inReminder: v), subtitle: t(ui, 'phoneInReminderSub')),
                    ],
                  ]),
                  const SizedBox(height: 12),
                  _inset(
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      onPressed: busy ? null : _addHolidays,
                      icon: AnimatedSwitcher(
                        duration: _turn(context),
                        transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
                        child: Icon(holidays > 0 ? Icons.check : Icons.event_available_outlined, key: ValueKey(holidays > 0)),
                      ),
                      label: Text(t(ui, 'phoneHolidayAdd')),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _inset(Text(t(ui, 'phoneHolidayAddSub'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall)),
                ],
              ),
            ),
          ),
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
      _heading(context, Icons.check, t(ui, 'setupReadyTitle'), t(ui, 'setupReadySub')),
      _away(3, _group([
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
      ])),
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
        _Rise(index: 1, direction: direction, child: LangRadios(store: store, uiLang: ui)),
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
                    _away(-4, _inset(_progress(context, ui))),
                    Expanded(
                      child: ClipRect(
                        child: AnimatedSwitcher(
                          duration: _turn(context),
                          switchInCurve: Curves.easeInOutCubicEmphasized,
                          switchOutCurve: Curves.easeInOutCubicEmphasized.flipped,
                          layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
                          transitionBuilder: (child, animation) {
                            final entering = child.key == ValueKey(page);
                            final from = Offset((entering ? 1.0 : -1.0) * direction, 0);
                            return IgnorePointer(
                              ignoring: !entering,
                              child: SlideTransition(position: Tween<Offset>(begin: from, end: Offset.zero).animate(animation), child: child),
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
                    _away(4, _inset(_footer(ui))),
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
  const _Rise({required this.index, required this.direction, required this.child});
  final int index;
  final int direction;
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
        child: Transform.translate(offset: Offset(36.0 * direction * (1 - shown), 12 * (1 - shown)), child: child),
      ),
    );
  }
}

class _FinishOverlay extends StatefulWidget {
  const _FinishOverlay({
    required this.store,
    required this.oldTitle,
    required this.oldSub,
    required this.title,
    required this.sub,
    required this.iconFrom,
    required this.titleFrom,
    required this.subFrom,
    required this.onEnter,
    required this.onDone,
  });
  final AppStore store;
  final String oldTitle;
  final String oldSub;
  final String title;
  final String sub;
  final Rect iconFrom;
  final Rect titleFrom;
  final Rect subFrom;
  final VoidCallback onEnter;
  final VoidCallback onDone;

  @override
  State<_FinishOverlay> createState() => _FinishOverlayState();
}

class _FinishOverlayState extends State<_FinishOverlay> with TickerProviderStateMixin {
  static const int _flyMs = 620;
  static const int _holdMs = 880;
  static const int _morphMs = 520;
  static const int _splashMs = 620;
  static const int _openMs = 480;

  static const int _holdEnd = _flyMs + _holdMs;
  static const int _morphEnd = _holdEnd + _morphMs;
  static const int _splashEnd = _morphEnd + _splashMs;
  static const int _totalMs = _splashEnd + _openMs;

  static const int _enterMs = 950;
  static const int _splashMountMs = _morphEnd - 220;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _totalMs),
  );
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  final _splashIconKey = GlobalKey();
  Rect? _splashIconRect;
  bool _entered = false;
  bool _loaded = false;
  bool _splashMeasured = false;
  bool _splashMounted = false;
  Widget? _splashLayer;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_tick);
    _controller.forward().whenComplete(_finish);
    _load();
  }

  void _finish() {
    if (!_controller.isCompleted) return;
    openWindow.value = null;
    if (mounted) widget.onDone();
  }

  /// Delay asset decoding briefly so frame 1 of the fly-in runs uncontested.
  Future<void> _load() async {
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (!mounted) return;
    await preloadAssets(context).timeout(const Duration(seconds: 15), onTimeout: () {});
    if (!mounted) return;
    _loaded = true;
    _pulse.stop();
    if (!_controller.isAnimating && !_controller.isCompleted) {
      _controller.forward().whenComplete(_finish);
    }
  }

  void _measureSplashIcon() {
    if (_splashMeasured) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _splashMeasured) return;
      final box = _splashIconKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        _splashMeasured = true;
        _splashIconRect = box.localToGlobal(Offset.zero, ancestor: context.findRenderObject()) & box.size;
      }
    });
  }

  void _tick() {
    final ms = _controller.value * _totalMs;

    // Quietly mount Calendar behind the overlay while holding at "You're all set".
    if (!_entered && ms >= _enterMs) {
      _entered = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onEnter();
      });
    }

    // Mount SplashPage slightly before it fades in so its first frame never stutters.
    if (!_splashMounted && ms >= _splashMountMs) {
      _splashMounted = true;
      _splashLayer = RepaintBoundary(
        child: SplashPage(store: widget.store, iconKey: _splashIconKey, hideIcon: true),
      );
      _measureSplashIcon();
    }

    // Pause cleanly at the end of the hold only if assets are still loading,
    // keeping a gentle breathing halo so the pause feels alive.
    if (!_loaded && ms >= _holdEnd && _controller.isAnimating) {
      _controller.stop();
      _controller.value = _holdEnd / _totalMs;
      if (!_pulse.isAnimating) _pulse.repeat();
    }

    // Keep the breathing pulse alive only during hold.
    if (ms >= _flyMs && ms < _holdEnd && !_pulse.isAnimating && !_controller.isCompleted) {
      _pulse.repeat();
    } else if (ms >= _morphEnd && _pulse.isAnimating) {
      _pulse.stop();
    }

    // Drive the GPU-composited OpenWindow reveal during the final icon-to-app zoom.
    if (ms >= _splashEnd) {
      final p = ((ms - _splashEnd) / _openMs).clamp(0.0, 1.0);
      final open = scaleOpenCurve.transform(p);
      final size = MediaQuery.sizeOf(context);
      final from = _targetIconRect(size);
      openWindow.value = _controller.isCompleted ? null : Rect.lerp(from, Offset.zero & size, open)!;
    }
  }

  Rect _targetIconRect(Size size) =>
      _splashIconRect ?? Rect.fromCenter(center: Offset(size.width / 2, size.height / 2 - 58), width: 128, height: 128);

  double _seg(double ms, double start, double end) => ((ms - start) / (end - start)).clamp(0.0, 1.0);

  @override
  void dispose() {
    openWindow.value = null;
    _controller.removeListener(_tick);
    _controller.dispose();
    _pulse.dispose();
    super.dispose();
  }

  Widget _buildCachedText(String text, TextStyle style, double width) => RepaintBoundary(
        child: SizedBox(
          width: width,
          child: Text(text, textAlign: TextAlign.center, style: style),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final size = MediaQuery.sizeOf(context);
    final bg = theme.scaffoldBackgroundColor;
    final textWidth = math.min(size.width - 40, 420.0);
    final oldTitleStyle = DefaultTextStyle.of(context).style.merge(theme.textTheme.headlineSmall);
    final oldSubStyle = DefaultTextStyle.of(context).style.merge(TextStyle(color: cs.onSurfaceVariant, height: 1.5));

    final oldTitleWidget = _buildCachedText(widget.oldTitle, oldTitleStyle, math.max(widget.titleFrom.width + 4, textWidth));
    final oldSubWidget = _buildCachedText(widget.oldSub, oldSubStyle, math.max(widget.subFrom.width + 4, textWidth));
    final newTitleWidget = _buildCachedText(widget.title, oldTitleStyle, textWidth);
    final newSubWidget = _buildCachedText(widget.sub, oldSubStyle, textWidth);

    final appIconArtwork = RepaintBoundary(
      child: Image.asset(
        'assets/icons/icon-512.png',
        width: 96,
        height: 96,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const Icon(Icons.calendar_month, size: 64, color: Color(0xFF9A3B38)),
      ),
    );

    final holdCenter = Offset(size.width / 2, size.height / 2 - 58);

    return Material(
      type: MaterialType.transparency,
      child: AnimatedBuilder(
        animation: Listenable.merge([_controller, _pulse]),
          builder: (context, _) {
            final ms = _controller.value * _totalMs;

            // Phase progress values
            final bgIn = Curves.easeOut.transform(_seg(ms, 0, 220));
            final fly = Curves.easeInOutCubicEmphasized.transform(_seg(ms, 0, 560));
            final grow = Curves.easeOutBack.transform(_seg(ms, 180, _flyMs));
            final morph = Curves.easeInOutCubicEmphasized.transform(_seg(ms, _holdEnd, _morphEnd));
            final splashIn = Curves.easeOutCubic.transform(_seg(ms, _morphEnd, _morphEnd + 380));
            final splashAlign = Curves.easeInOutCubicEmphasized.transform(_seg(ms, _morphEnd, _morphEnd + 340));
            final openRaw = _seg(ms, _splashEnd, _totalMs);
            final open = scaleOpenCurve.transform(openRaw);

            // Text transitions (GPU-composited fade + slide, zero per-letter layout)
            final oldOut = Curves.easeIn.transform(_seg(ms, 0, 200));
            final newIn = Curves.easeOutCubic.transform(_seg(ms, 220, 580));
            final newOut = Curves.easeInCubic.transform(_seg(ms, _holdEnd, _holdEnd + 260));
            final newAlpha = (newIn * (1 - newOut)).clamp(0.0, 1.0);
            final newDy = (1 - newIn) * 20 + newOut * 16;

            // Hero icon rect across all phases
            final checkDiameter = widget.iconFrom.width + (116.0 - widget.iconFrom.width) * grow.clamp(0.0, 1.12);
            final checkCenter = Offset.lerp(widget.iconFrom.center, holdCenter, fly)!;
            final checkRect = Rect.fromCenter(center: checkCenter, width: checkDiameter, height: checkDiameter);
            final iconSquareRect = Rect.fromCenter(center: holdCenter, width: 128, height: 128);
            final targetRect = _targetIconRect(size);

            Rect heroRect;
            if (ms < _holdEnd) {
              heroRect = checkRect;
            } else if (ms < _morphEnd) {
              heroRect = Rect.lerp(checkRect, iconSquareRect, morph)!;
            } else if (ms < _splashEnd) {
              heroRect = Rect.lerp(iconSquareRect, targetRect, splashAlign)!;
            } else {
              heroRect = Rect.lerp(targetRect, Offset.zero & size, open)!;
            }

            final heroRadius = ms < _holdEnd
                ? heroRect.shortestSide / 2
                : ms < _morphEnd
                    ? (heroRect.shortestSide / 2) + (32.0 - heroRect.shortestSide / 2) * morph
                    : 32.0 * (1 - open);

            final checkBg = Color.lerp(cs.primaryContainer, cs.primary, fly)!;
            final heroBg = ms < _holdEnd ? checkBg : Color.lerp(checkBg, Colors.white, morph)!;
            final checkFg = Color.lerp(cs.onPrimaryContainer, cs.onPrimary, fly)!;
            final checkAlpha = (1 - _seg(morph, 0.0, 0.55)).clamp(0.0, 1.0);
            final artAlpha = Curves.easeOutCubic.transform(_seg(morph, 0.22, 0.92));
            final heroFadeOut = 1 - Curves.easeOut.transform(_seg(openRaw, 0.0, 0.30));

            // Halo pulse during hold
            final haloFade = (1 - morph) * _seg(ms, 260, 520);
            final pulseT = _pulse.value;
            final haloScale = 1.0 + 0.34 * Curves.easeOut.transform(pulseT);
            final haloAlpha = (0.28 * (1 - pulseT) * haloFade).clamp(0.0, 1.0);

            final isOpening = openRaw > 0 && open < 1;
            final isClosing = false;
            final splashLayer = _splashLayer;
            final overlay = Stack(
              fit: StackFit.expand,
              children: [
                // 1. Clean opaque setup background (stops once splash fully covers or opens)
                if (splashIn < 1 && openRaw == 0)
                  bgIn >= 1
                      ? ColoredBox(color: bg)
                      : Opacity(opacity: bgIn, child: ColoredBox(color: bg)),

                // 2. Warm Splash backdrop (pre-laid out invisibly, fades in during Phase D, peels open in Phase E)
                if (splashLayer != null && open < 1)
                  splashIn <= 0
                      ? Visibility(
                          visible: false,
                          maintainSize: true,
                          maintainAnimation: true,
                          maintainState: true,
                          child: splashLayer,
                        )
                      : openRaw > 0
                          ? ClipPath(
                              clipper: _HoleClipper(window: heroRect, radius: heroRadius),
                              child: splashLayer,
                            )
                          : splashIn >= 1
                              ? splashLayer
                              : Opacity(
                                  opacity: splashIn,
                                  child: Transform.scale(
                                    scale: 1.04 - 0.04 * splashIn,
                                    child: splashLayer,
                                  ),
                                ),

                // 3. Old setup summary title & subtitle fading swiftly out of the checkmark's path
                if (oldOut < 1) ...[
                  Positioned(
                    left: (size.width - math.max(widget.titleFrom.width + 4, textWidth)) / 2,
                    top: widget.titleFrom.top + 12 * oldOut,
                    child: Opacity(opacity: 1 - oldOut, child: oldTitleWidget),
                  ),
                  Positioned(
                    left: (size.width - math.max(widget.subFrom.width + 4, textWidth)) / 2,
                    top: widget.subFrom.top + 12 * oldOut,
                    child: Opacity(opacity: 1 - oldOut, child: oldSubWidget),
                  ),
                ],

                // 4. "You're all set" title & subtitle gliding in below the checkmark
                if (newAlpha > 0)
                  Positioned(
                    left: (size.width - textWidth) / 2,
                    top: holdCenter.dy + 76 + newDy,
                    child: Opacity(
                      opacity: newAlpha,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          newTitleWidget,
                          const SizedBox(height: 10),
                          newSubWidget,
                        ],
                      ),
                    ),
                  ),

                // 5. Subtle breathing halo behind the checkmark during the celebratory hold
                if (haloAlpha > 0.01)
                  Positioned.fromRect(
                    rect: heroRect,
                    child: IgnorePointer(
                      child: Transform.scale(
                        scale: haloScale,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: cs.primary.withValues(alpha: haloAlpha),
                          ),
                        ),
                      ),
                    ),
                  ),

                // 6. Hero morphing badge: Checkmark circle -> Khmer Calendar App Icon -> Expanding window
                if (heroFadeOut > 0)
                  Positioned.fromRect(
                    rect: heroRect,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: heroBg.withValues(alpha: heroFadeOut),
                        borderRadius: BorderRadius.circular(heroRadius),
                        boxShadow: morph > 0 && openRaw == 0
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.28 * morph),
                                  blurRadius: 36 * morph,
                                  offset: Offset(0, 14 * morph),
                                ),
                                if (splashIn > 0)
                                  BoxShadow(
                                    color: Colors.white.withValues(alpha: 0.12 * splashIn),
                                    spreadRadius: 8 * splashIn,
                                  ),
                              ]
                            : null,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (checkAlpha > 0)
                            Opacity(
                              opacity: (checkAlpha * heroFadeOut).clamp(0.0, 1.0),
                              child: Transform.scale(
                                scale: 1 - 0.35 * morph,
                                child: Icon(
                                  Icons.check_rounded,
                                  size: heroRect.shortestSide * 0.5,
                                  color: checkFg,
                                ),
                              ),
                            ),
                          if (artAlpha > 0)
                            Opacity(
                              opacity: (artAlpha * heroFadeOut).clamp(0.0, 1.0),
                              child: Transform.scale(
                                scale: 0.72 + 0.28 * artAlpha,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(22 * (1 - open)),
                                  child: appIconArtwork,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
            // While opening into Calendar (isOpening), let touches pass through to the live UI.
            if (isOpening && !isClosing) return IgnorePointer(ignoring: true, child: overlay);
            return AbsorbPointer(child: overlay);
          },
      ),
    );
  }
}

class _HoleClipper extends CustomClipper<Path> {
  const _HoleClipper({required this.window, required this.radius});
  final Rect window;
  final double radius;

  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addRRect(RRect.fromRectAndRadius(window, Radius.circular(radius)));

  @override
  bool shouldReclip(_HoleClipper old) => old.window != window || old.radius != radius;
}
