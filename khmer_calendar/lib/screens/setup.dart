import 'dart:math' as math;
import 'dart:ui' show BoxHeightStyle;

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

class _FinishOverlayState extends State<_FinishOverlay> with SingleTickerProviderStateMixin {
  static const double _enterAt = 0.34;
  static const double _openAt = 0.46;
  static const int _totalMs = _moveMs + _holdMs + _openMs;
  static const int _holdMs = 2700;
  static const int _moveMs = 552;
  static const int _openMs = 900;
  /// The calendar is built while nothing moves, so its first frame cannot stutter the animation.
  static const int _enterMs = 1600;
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: _totalMs));
  bool _entered = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_tick);
    _play();
    _load();
  }

  void _play() => _controller.forward().whenComplete(() {
        if (mounted) widget.onDone();
      });

  /// Assets load behind the check. The app opens only once they are in, and a
  /// slow connection never holds it for more than 20 seconds.
  Future<void> _load() async {
    await preloadAssets(context).timeout(const Duration(seconds: 20), onTimeout: () {});
    if (!mounted) return;
    _loaded = true;
    if (!_controller.isAnimating && !_controller.isCompleted) _play();
  }

  /// Timeline of the fly and open motion, paused at [_openAt] so the new text can be read.
  double get _v {
    final ms = _controller.value * _totalMs;
    if (ms < _moveMs) return _openAt * ms / _moveMs;
    if (ms < _moveMs + _holdMs) return _openAt;
    return _openAt + (1 - _openAt) * (ms - _moveMs - _holdMs) / _openMs;
  }

  Rect _iconRect(Size size) {
    final v = _v;
    final fly = Curves.easeInOutCubic.transform(const Interval(0, 0.38).transform(v));
    final grow = Curves.easeOutBack.transform(const Interval(0.22, _openAt).transform(v));
    final center = Offset.lerp(widget.iconFrom.center, Offset(size.width / 2, size.height / 2 - 60), fly)!;
    return Rect.fromCircle(center: center, radius: widget.iconFrom.width / 2 * (1 + 0.6 * grow));
  }

  double get _open => scaleOpenCurve.transform(const Interval(_openAt, 1).transform(_v));

  Rect _window(Size size) => Rect.lerp(_iconRect(size), Offset.zero & size, _open)!;

  void _tick() {
    // Wait at the end of the pause, where nothing is moving.
    if (!_loaded && _controller.value * _totalMs >= _moveMs + _holdMs) _controller.stop();
    if (_v >= _enterAt) {
      openWindow.value = _controller.isCompleted ? null : _window(MediaQuery.sizeOf(context));
    }
    if (_entered || _controller.value * _totalMs < _enterMs) return;
    _entered = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onEnter());
  }

  @override
  void dispose() {
    openWindow.value = null;
    _controller.removeListener(_tick);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final size = MediaQuery.sizeOf(context);
    final tint = Color.alphaBlend(cs.primary.withValues(alpha: 0.16), theme.scaffoldBackgroundColor);
    return Material(
      type: MaterialType.transparency,
      child: AbsorbPointer(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final v = _v;
            final open = _open;
            final icon = _iconRect(size);
            final window = _window(size);
            final radius = window.shortestSide / 2 * (1 - open);
            final fly = Curves.easeInOutCubic.transform(const Interval(0.04, 0.42).transform(v));
            final iconShown = 1 - const Interval(0, 0.22).transform(open);
            final textLeft = 1 - const Interval(0, 0.5).transform(open);
            final middle = Offset(size.width / 2, size.height / 2 - 60);
            Widget flying(Rect from, double below, Widget child) {
              final to = Offset(size.width / 2, middle.dy + below + from.height / 2);
              final center = Offset.lerp(from.center, to, fly)! + Offset(0, 120 * open);
              final width = math.max(from.width + 2, math.min(size.width - 32, 420.0));
              return Positioned(
                key: ValueKey(below),
                left: center.dx - width / 2,
                top: center.dy - from.height / 2,
                width: width,
                child: Transform.scale(scale: textLeft, child: child),
              );
            }

            return Stack(
              fit: StackFit.expand,
              children: [
                if (v >= _enterAt - 0.04)
                  CustomPaint(
                    painter: _CoverPainter(
                      window: window,
                      radius: radius,
                      color: Color.lerp(theme.scaffoldBackgroundColor, tint, const Interval(_openAt, 0.8).transform(v))!,
                      hole: v >= _openAt,
                    ),
                  ),
                flying(
                  widget.titleFrom,
                  56,
                  _FlipLetters(
                    animation: _controller,
                    totalMs: _totalMs,
                    from: widget.oldTitle,
                    to: widget.title,
                    fromWidth: widget.titleFrom.width + 2,
                    style: DefaultTextStyle.of(context).style.merge(theme.textTheme.headlineSmall),
                  ),
                ),
                flying(
                  widget.subFrom,
                  100,
                  _FlipLetters(
                    animation: _controller,
                    totalMs: _totalMs,
                    from: widget.oldSub,
                    to: widget.sub,
                    fromWidth: widget.subFrom.width + 2,
                    style: DefaultTextStyle.of(context).style.merge(TextStyle(color: cs.onSurfaceVariant, height: 1.5)),
                  ),
                ),
                if (iconShown > 0)
                  Positioned.fromRect(
                    rect: open > 0 ? window : icon,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color.lerp(cs.primaryContainer, cs.primary, fly)!.withValues(alpha: iconShown),
                        borderRadius: BorderRadius.circular(open > 0 ? radius : icon.width / 2),
                      ),
                      child: Icon(Icons.check, size: icon.width / 2, color: Color.lerp(cs.onPrimaryContainer, cs.onPrimary, fly)!.withValues(alpha: iconShown)),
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

class _CoverPainter extends CustomPainter {
  const _CoverPainter({required this.window, required this.radius, required this.color, required this.hole});
  final Rect window;
  final double radius;
  final Color color;
  final bool hole;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = RRect.fromRectAndRadius(window, Radius.circular(radius));
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    if (hole) path.addRRect(frame);
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_CoverPainter old) => old.window != window || old.radius != radius || old.color != color || old.hole != hole;
}

/// Flips [from] into [to] one letter after another.
class _FlipLetters extends StatefulWidget {
  const _FlipLetters({required this.animation, required this.totalMs, required this.from, required this.to, required this.fromWidth, required this.style});
  final Animation<double> animation;
  final int totalMs;
  final String from;
  final String to;
  final double fromWidth;
  final TextStyle style;

  @override
  State<_FlipLetters> createState() => _FlipLettersState();
}

class _FlipLettersState extends State<_FlipLetters> {
  // A Khmer letter keeps its subscripts and vowels, so it still shapes correctly.
  static final _letter = RegExp(r'[\u1780-\u17B3](?:\u17D2[\u1780-\u17B3]|[\u17B4-\u17D1\u17D3\u17DD])*|.', unicode: true, dotAll: true);
  List<(TextPainter, Offset)>? _from;
  List<(TextPainter, Offset)>? _to;
  double _width = 0;
  double _height = 0;

  /// Lays each letter out once, at its place in the whole paragraph.
  List<(TextPainter, Offset)> _layout(String text, double wrap, TextScaler scaler) {
    final whole = TextPainter(text: TextSpan(text: text, style: widget.style), textAlign: TextAlign.center, textDirection: TextDirection.ltr, textScaler: scaler)
      ..layout(minWidth: wrap, maxWidth: wrap);
    final letters = <(TextPainter, Offset)>[];
    for (final match in _letter.allMatches(text)) {
      final boxes = whole.getBoxesForSelection(TextSelection(baseOffset: match.start, extentOffset: match.end), boxHeightStyle: BoxHeightStyle.max);
      if (boxes.isEmpty || match[0]!.trim().isEmpty) continue;
      final painter = TextPainter(text: TextSpan(text: match[0], style: widget.style), textDirection: TextDirection.ltr, textScaler: scaler)..layout();
      letters.add((painter, Offset((_width - wrap) / 2 + boxes.first.left, boxes.first.top)));
    }
    _height = math.max(_height, whole.height);
    whole.dispose();
    return letters;
  }

  void _clear() {
    for (final (painter, _) in [...?_from, ...?_to]) {
      painter.dispose();
    }
    _from = null;
    _to = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (_from == null || _width != box.maxWidth) {
          _clear();
          _width = box.maxWidth;
          _height = 0;
          final scaler = MediaQuery.textScalerOf(context);
          _from = _layout(widget.from, math.min(widget.fromWidth, _width), scaler);
          _to = _layout(widget.to, _width, scaler);
        }
        return RepaintBoundary(
          child: CustomPaint(size: Size(_width, _height), painter: _FlipPainter(widget.animation, widget.totalMs, _from!, _to!)),
        );
      });
}

class _FlipPainter extends CustomPainter {
  _FlipPainter(this.animation, this.totalMs, this.from, this.to) : super(repaint: animation);
  final Animation<double> animation;
  final int totalMs;
  final List<(TextPainter, Offset)> from;
  final List<(TextPainter, Offset)> to;

  static const _startMs = 200;
  static const _spanMs = 1100;
  static const _letterMs = 360;

  @override
  void paint(Canvas canvas, Size size) {
    final ms = animation.value * totalMs;
    final count = math.max(from.length, to.length);
    final step = count > 1 ? (_spanMs - _letterMs) / (count - 1) : 0.0;
    void letters(List<(TextPainter, Offset)> list, bool entering) {
      for (var i = 0; i < list.length; i++) {
        final p = Curves.easeInOut.transform(((ms - _startMs - i * step) / _letterMs).clamp(0.0, 1.0));
        if ((p >= 0.5) != entering) continue;
        final (painter, at) = list[i];
        final middle = at.dy + painter.height / 2;
        canvas.save();
        canvas.translate(0, middle);
        canvas.scale(1, math.cos(p * math.pi).abs());
        canvas.translate(0, -middle);
        painter.paint(canvas, at);
        canvas.restore();
      }
    }

    letters(from, false);
    letters(to, true);
  }

  @override
  bool shouldRepaint(_FlipPainter old) => old.from != from || old.to != to;
}
