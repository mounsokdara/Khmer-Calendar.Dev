import 'dart:async';
import 'dart:ui' show PlatformDispatcher;
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'web_theme_color.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'haptics.dart';
import 'web_audio.dart';
import 'home_screen.dart';
import 'i18n.dart';
import 'net.dart';
import 'permissions.dart';
import 'portable.dart';
import 'reminders.dart';
import 'screens/events.dart';
import 'screens/licenses.dart';
import 'screens/more.dart';
import 'screens/more/changelog_page.dart';
import 'screens/more/privacy_policy_page.dart';
import 'screens/more/phone_calendar_page.dart';
import 'screens/calendar.dart';
import 'screens/setup.dart';
import 'screens/shell.dart';
import 'screens/splash.dart';
import 'screens/today.dart';
import 'screens/weather_page.dart';
import 'screens/widget_pick.dart';
import 'screens/widget_config.dart';
import 'widgets/global_horizontal_wheel.dart';
import 'store.dart';
import 'widgets/stroke_text.dart';
import 'theme.dart';
import 'windows_native.dart';
import 'widgets/scale_open.dart';

final store = AppStore();

Future<void> main(List<String> args) async {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Kantumruy Pro'], await rootBundle.loadString('assets/licenses/KantumruyPro-OFL.txt'));
  });
  WidgetsFlutterBinding.ensureInitialized();
  await setupPortableStorage();

  final background =
      args.contains('--autostart') || args.contains('--background');

  if (background) {
    await _runBackgroundService();
    return;
  }

  primeWebAudio();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  IntlHelper.localeName =
      WidgetsBinding.instance.platformDispatcher.locale.languageCode;
  await Future.wait([NetStatus.start(), Haptics.instance.init()]);
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
    unawaited(setupWindowsToastIdentity());
  }
  runApp(KhmerCalendarApp(store: store));
  store.hydrate().then((_) => applyStoredPermissions(store));
}

Future<void> _runBackgroundService() async {
  Future<void> guarded(String what, Future<void> Function() fn) async {
    try {
      await fn();
    } catch (e) {
      debugPrint('background $what: $e');
    }
  }

  await guarded('net', NetStatus.start);
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
    await guarded('toast identity', () async {
      await setupWindowsToastIdentity();
    });
  }
  await guarded('hydrate', store.hydrate);
  await guarded('permissions', () => applyStoredPermissions(store));
  if (store.notifyOn) {
    await guarded('engine', initReminderEngine);
    await guarded('sync', () => syncReminders(store));
  }

  while (true) {
    await Future<void>.delayed(const Duration(minutes: 2));
    try {
      await store.hydrate();
      if (store.notifyOn) {
        await initReminderEngine();
        await syncReminders(store);
      } else {
        await cancelAllReminders();
      }
    } catch (e) {
      debugPrint('background sync: $e');
    }
  }
}

class KhmerCalendarApp extends StatefulWidget {
  const KhmerCalendarApp({super.key, required this.store});
  final AppStore store;

  @override
  State<KhmerCalendarApp> createState() => _KhmerCalendarAppState();
}

class _KhmerCalendarAppState extends State<KhmerCalendarApp> {
  late final GoRouter router;
  bool _floatingPick = false;

  /// Set once at launch. A first launch goes straight to setup, which loads the
  /// assets itself when it finishes.
  bool? _returning;
  String _visualSig = '';

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStore);
    StrokeText.enabled = widget.store.textStroke;
    final launchRoute = PlatformDispatcher.instance.defaultRouteName;
    final floatingPick = launchRoute.startsWith('/widget-pick') ||
        launchRoute.startsWith('/widget-config');
    if (!floatingPick &&
        launchRoute.startsWith('/') &&
        launchRoute != '/' &&
        launchRoute != '/splash') {
      widget.store.pendingRoute = launchRoute;
    }
    _floatingPick = floatingPick;
    router = GoRouter(
      refreshListenable: widget.store.routerTick,
      initialLocation: floatingPick ? launchRoute : '/splash',
      redirect: (ctx, state) {
        if (state.uri.path == '/widget-pick' ||
            state.uri.path == '/widget-config') {
          return null;
        }
        if (!widget.store.hydrated) return '/splash';
        if (!widget.store.setupDone && state.uri.path != '/get-started') {
          return '/get-started';
        }
        if (widget.store.setupDone) {
          final pending = widget.store.takePendingRoute();
          if (pending != null) return pending;
        }
        if (widget.store.setupDone &&
            (state.uri.path == '/get-started' ||
                state.uri.path == '/splash' ||
                state.uri.path == '/')) {
          switch (widget.store.lastTab) {
            case TabId.today:
              return '/day';
            case TabId.events:
              return '/events';
            case TabId.weather:
              return '/weather';
            case TabId.more:
              return '/more';
            case TabId.calendar:
              return '/calendar';
          }
        }
        return null;
      },
      routes: [
        GoRoute(
            path: '/splash',
            builder: (_, _) => SplashPage(store: widget.store)),
        GoRoute(
            path: '/get-started',
            pageBuilder: (_, state) => MaterialPage(
                  key: const ValueKey('get-started'),
                  child: SetupPage(
                    store: widget.store,
                    stage: int.tryParse(state.uri.queryParameters['stage'] ?? '') ?? 0,
                  ),
                )),
        ShellRoute(
          builder: (ctx, state, child) =>
              OpenWindow(child: AppShell(store: widget.store, child: child)),
          routes: [
            GoRoute(
                path: '/day',
                builder: (_, _) => TodayPage(store: widget.store)),
            GoRoute(
                path: '/calendar',
                builder: (_, _) => CalendarPage(store: widget.store)),
            GoRoute(
                path: '/events',
                builder: (_, _) => EventsPage(store: widget.store)),
            GoRoute(
                path: '/weather',
                builder: (_, _) => WeatherPage(store: widget.store)),
            GoRoute(
                path: '/more',
                builder: (_, _) => MorePage(store: widget.store)),
          ],
        ),
        GoRoute(
          path: '/widget-pick',
          builder: (_, state) => WidgetPickPage(
            store: widget.store,
            widgetId:
                int.tryParse(state.uri.queryParameters['id'] ?? '') ?? 0,
            year: int.tryParse(state.uri.queryParameters['y'] ?? '') ??
                DateTime.now().year,
            month: int.tryParse(state.uri.queryParameters['m'] ?? '') ??
                DateTime.now().month,
          ),
        ),
        GoRoute(
          path: '/widget-config',
          builder: (_, state) => WidgetConfigPage(
            store: widget.store,
            widgetId:
                int.tryParse(state.uri.queryParameters['id'] ?? '') ?? 0,
          ),
        ),
        GoRoute(
            path: '/settings',
            builder: (_, _) => SettingsPage(store: widget.store)),
        GoRoute(
            path: '/settings/theme',
            builder: (_, _) => ThemePage(store: widget.store)),
        GoRoute(
            path: '/settings/notifications',
            builder: (_, _) => NotificationsPage(store: widget.store)),
        GoRoute(
            path: '/settings/sounds',
            builder: (_, _) => SoundsPage(store: widget.store)),
        GoRoute(
            path: '/settings/privacy',
            builder: (_, _) => PrivacyPage(store: widget.store)),
        GoRoute(
            path: '/settings/phone-calendar',
            builder: (_, _) => PhoneCalendarPage(store: widget.store)),
        GoRoute(
            path: '/settings/clear',
            builder: (_, _) => ClearPage(store: widget.store)),
        GoRoute(
            path: '/about',
            builder: (_, _) => AboutPage(store: widget.store)),
        GoRoute(
            path: '/changelog',
            builder: (_, _) => ChangelogPage(store: widget.store)),
        GoRoute(
            path: '/privacy-policy',
            builder: (_, _) => PrivacyPolicyPage(store: widget.store)),
        GoRoute(
          path: '/license',
          builder: (_, _) => OssLicensePage(store: widget.store),
          routes: [
            GoRoute(
                path: 'app',
                builder: (_, _) => AppLicensePage(store: widget.store)),
            GoRoute(
              path: 'pkg/:name',
              builder: (_, state) => PackageLicensePage(
                store: widget.store,
                package: Uri.decodeComponent(
                    state.pathParameters['name'] ?? ''),
              ),
            ),
          ],
        ),
        GoRoute(
            path: '/tools',
            builder: (_, _) => ToolsPage(store: widget.store)),
        GoRoute(
            path: '/tools/datecalculator',
            builder: (_, _) => DateCalcPage(store: widget.store)),
        GoRoute(
            path: '/download',
            builder: (_, _) => DownloadPage(store: widget.store)),
      ],
    );
  }

  void _onStore() {
    final s = widget.store;
    StrokeText.enabled = s.textStroke;
    final sig =
        '${s.theme}|${s.colorScheme}|${s.materialYou}|${s.dynamicColor}|${s.extraDark}|${s.accentColor}|${s.highlightColor}|${s.highlightAlpha}|${s.lang}|${s.hydrated}|${s.setupDone}';
    if (sig == _visualSig) return;
    _visualSig = sig;
    setState(() {});
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStore);
    super.dispose();
  }

  ThemeData _theme(Brightness brightness,
      {required bool extraDark, ColorScheme? dynamicScheme}) {
    final s = widget.store;
    return buildTheme(
      brightness: brightness,
      scheme: s.colorScheme,
      extraDark: extraDark,
      materialYou: s.materialYou,
      dynamicColor: s.dynamicColor,
      accentColor: s.accentColor,
      highlightColor: s.highlightColor,
      highlightAlpha: s.highlightAlpha,
      dynamicScheme: s.dynamicColor ? dynamicScheme : null,
    ).copyWith(
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          maximumSize: const Size(360, 48),
          minimumSize: const Size(0, 48),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          maximumSize: const Size(360, 48),
          minimumSize: const Size(0, 48),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          maximumSize: const Size(360, 48),
          minimumSize: const Size(0, 48),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final lightTheme = _theme(Brightness.light,
            extraDark: false, dynamicScheme: lightDynamic);
        final darkTheme = _theme(Brightness.dark,
            extraDark: s.extraDark, dynamicScheme: darkDynamic);
        syncWidgetTheme(s, lightTheme.colorScheme, darkTheme.colorScheme);
        return MaterialApp.router(
          title: s.lang == Lang.en ? 'Khmer Calendar' : 'ប្រតិទិនខ្មែរ',
          debugShowCheckedModeBanner: false,
          scrollBehavior: const _AppScrollBehavior(),
          locale: Locale(s.lang == Lang.en ? 'en' : 'km'),
          supportedLocales: const [Locale('km'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: lightTheme,
          darkTheme: darkTheme,
          themeMode: s.theme == 'light'
              ? ThemeMode.light
              : s.theme == 'dark'
                  ? ThemeMode.dark
                  : ThemeMode.system,
          routerConfig: router,
          builder: (context, child) {
            final platformDark =
                MediaQuery.platformBrightnessOf(context) == Brightness.dark;
            final activeMode = s.theme == 'light'
                ? ThemeMode.light
                : s.theme == 'dark'
                    ? ThemeMode.dark
                    : ThemeMode.system;
            final targetTheme = activeMode == ThemeMode.light
                ? lightTheme
                : activeMode == ThemeMode.dark
                    ? darkTheme
                    : (platformDark ? darkTheme : lightTheme);
            syncWebThemeColor(
              lightTheme.colorScheme,
              darkTheme.colorScheme,
              mode: activeMode,
            );
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: systemBarStyle(
                  targetTheme, targetTheme.colorScheme.surface),
              child: ScaleOpenBoot(
                ready: !_floatingPick && s.hydrated && (_returning ??= s.setupDone),
                cover: (iconKey, away) => SplashPage(store: s, iconKey: iconKey, hideIcon: away),
                icon: const ColoredBox(color: Colors.white, child: FittedBox(child: SplashIcon())),
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
        );
      },
    );
  }
}

class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
      };

  @override
  Set<LogicalKeyboardKey> get pointerAxisModifiers => {
        ...super.pointerAxisModifiers,
        LogicalKeyboardKey.altLeft,
        LogicalKeyboardKey.altRight,
      };

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    final bar = super.buildScrollbar(context, child, details);
    if (axisDirectionToAxis(details.direction) != Axis.horizontal) return bar;
    return GlobalHorizontalWheel(child: bar);
  }
}
