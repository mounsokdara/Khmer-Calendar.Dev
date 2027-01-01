import 'package:flutter/material.dart';

import '../../custom_components/slide_snackbar.dart';
import '../../i18n.dart';
import '../../permissions.dart';
import '../../phone_calendar.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets/overlay_page.dart';
import '../../widgets/sheet_kit.dart';

Future<bool> ensureCalendar(BuildContext context, AppStore store) async {
  if (await requestCalendar()) return true;
  if (!context.mounted) return false;
  return promptIfDenied(store, context: context, kind: 'calendar', allowed: calendarAllowed);
}

Future<void> togglePhoneCalendar(BuildContext context, AppStore store, bool on) async {
  if (on && !await ensureCalendar(context, store)) {
    if (context.mounted) showPermSnack(context, store.lang, 'calendar', false);
    return;
  }
  store.setPhonePrefs(on: on);
  await refreshPhoneEvents(store);
}

class PhoneCalendarPage extends StatefulWidget {
  const PhoneCalendarPage({super.key, required this.store});
  final AppStore store;

  @override
  State<PhoneCalendarPage> createState() => _PhoneCalendarPageState();
}

class _PhoneCalendarPageState extends State<PhoneCalendarPage> {
  List<PhoneCalendarInfo> _calendars = const [];
  bool _allowed = false;
  bool _busy = false;
  int _holidays = 0;
  AppLifecycleListener? _resume;

  @override
  void initState() {
    super.initState();
    _resume = AppLifecycleListener(onResume: _load);
    _load();
  }

  @override
  void dispose() {
    _resume?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final allowed = await calendarAllowed();
    final calendars = allowed ? await phoneCalendars() : const <PhoneCalendarInfo>[];
    final holidays = await phoneHolidayCount();
    if (!mounted) return;
    setState(() {
      _allowed = allowed;
      _calendars = calendars;
      _holidays = holidays;
    });
  }

  Future<void> _holidayJob(Future<bool> Function() job, {String? done}) async {
    if (_busy) return;
    if (!await ensureCalendar(context, widget.store) || !mounted) return;
    setState(() => _busy = true);
    final ok = await job();
    await _load();
    if (!mounted) return;
    setState(() => _busy = false);
    final message = ok ? done : 'phoneFailed';
    if (message != null) {
      SlideSnackBar.show(context, message: t(widget.store.lang, message), behavior: SnackBarBehavior.floating);
    }
  }

  @override
  Widget build(BuildContext context) {
    return WatchStore(
      store: widget.store,
      builder: (context, store) {
        final lang = store.lang;
        final on = store.phoneCalOn && _allowed;
        return OverlayScaffold(
          title: t(lang, 'phoneCalTitle'),
          body: ListView(
            padding: const EdgeInsets.symmetric(vertical: 16),
            children: [
              PageIntro(text: t(lang, 'phoneCalIntro'), icon: Icons.calendar_month_outlined),
              ContentWidth(
                maxWidth: listMaxWidth,
                child: SwitchListTile(
                  secondary: const Icon(Icons.visibility_outlined),
                  title: Text(t(lang, 'phoneShow')),
                  subtitle: Text(t(lang, 'phoneShowSub')),
                  value: on,
                  onChanged: (v) async {
                    await togglePhoneCalendar(context, store, v);
                    await _load();
                  },
                ),
              ),
              if (on) ...[
                SectionLabel(t(lang, 'phoneCalendarsSection')),
                ContentWidth(
                  maxWidth: listMaxWidth,
                  child: Column(
                    children: [
                      if (_calendars.isEmpty) ListTile(title: Text(t(lang, 'phoneNoCalendars'))),
                      for (final c in _calendars)
                        CheckboxListTile(
                          secondary: Icon(Icons.circle, color: c.color),
                          title: Text(c.name),
                          subtitle: c.account.isEmpty || c.account == c.name ? null : Text(c.account),
                          value: !store.phoneHidden.contains(c.id),
                          onChanged: (v) {
                            final hidden = {...store.phoneHidden};
                            v == true ? hidden.remove(c.id) : hidden.add(c.id);
                            store.setPhonePrefs(hidden: hidden.toList());
                            refreshPhoneEvents(store);
                          },
                        ),
                    ],
                  ),
                ),
                SectionLabel(t(lang, 'phoneAlsoSection')),
                ContentWidth(
                  maxWidth: listMaxWidth,
                  child: Column(
                    children: [
                      SwitchListTile(
                        secondary: const Icon(Icons.widgets_outlined),
                        title: Text(t(lang, 'phoneInWidget')),
                        subtitle: Text(t(lang, 'phoneInWidgetSub')),
                        value: store.phoneInWidget,
                        onChanged: (v) => store.setPhonePrefs(inWidget: v),
                      ),
                      SwitchListTile(
                        secondary: const Icon(Icons.notifications_outlined),
                        title: Text(t(lang, 'phoneInReminder')),
                        subtitle: Text(t(lang, 'phoneInReminderSub')),
                        value: store.phoneInReminder,
                        onChanged: (v) => store.setPhonePrefs(inReminder: v),
                      ),
                    ],
                  ),
                ),
              ],
              SectionLabel(t(lang, 'phoneHolidaySection')),
              ContentWidth(
                maxWidth: listMaxWidth,
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.event_available),
                      title: Text(t(lang, 'phoneHolidayAdd')),
                      subtitle: Text(
                        _holidays > 0
                            ? '${t(lang, 'phoneHolidayAddSub')}\n${t(lang, 'phoneHolidayCount')} $_holidays'
                            : t(lang, 'phoneHolidayAddSub'),
                      ),
                      trailing: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : null,
                      onTap: () => _holidayJob(() async => await addHolidaysToPhone(store.lang) > 0),
                    ),
                    if (_holidays > 0)
                      ListTile(
                        leading: const Icon(Icons.delete_outline),
                        title: Text(t(lang, 'phoneHolidayRemove')),
                        onTap: () => _holidayJob(removePhoneHolidays, done: 'phoneHolidayRemoved'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
