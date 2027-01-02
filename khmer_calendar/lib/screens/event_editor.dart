import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../calendar/recurrence.dart';
import '../custom_components/slide_snackbar.dart';
import '../dates.dart';
import '../i18n.dart';
import '../permissions.dart';
import '../phone_calendar.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/dialog_actions.dart';
import '../widgets/sheet_kit.dart' show InfoBanner;
import '../widgets/task_sheet.dart' show repeatLabelKey;
import 'more/phone_calendar_page.dart';

const eventColors = <int>[0, 0xFFD32F2F, 0xFFE64A19, 0xFFF9A825, 0xFF2E7D32, 0xFF00838F, 0xFF1565C0, 0xFF6A1B9A, 0xFFAD1457, 0xFF6D4C41, 0xFF546E7A];
const eventReminderChoices = <int>[0, 5, 10, 15, 30, 60, 120, 1440, 2880, 10080];
const eventStatuses = <String>['', 'tentative', 'cancelled'];

String eventStatusKey(String status) => switch (status) {
      'tentative' => 'statusTentative',
      'cancelled' => 'statusCancelled',
      _ => 'statusConfirmed',
    };

String reminderText(Lang lang, int minutes) {
  if (minutes == 0) return t(lang, 'reminderAtStart');
  final (count, key) = minutes % 10080 == 0
      ? (minutes ~/ 10080, 'reminderWeeks')
      : minutes % 1440 == 0
          ? (minutes ~/ 1440, 'reminderDays')
          : minutes % 60 == 0
              ? (minutes ~/ 60, 'reminderHours')
              : (minutes, 'reminderMinutes');
  var unit = t(lang, key);
  if (lang == Lang.en && count == 1) unit = unit.replaceFirst('s ', ' ');
  return '$count $unit';
}

Future<void> showEventEditor(BuildContext context, {required AppStore store, CalendarEvent? editing, String? date}) =>
    Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => EventEditorPage(store: store, editing: editing, date: date)),
    );

class EventEditorPage extends StatefulWidget {
  const EventEditorPage({super.key, required this.store, this.editing, this.date});
  final AppStore store;
  final CalendarEvent? editing;
  final String? date;

  @override
  State<EventEditorPage> createState() => _EventEditorPageState();
}

class _EventEditorPageState extends State<EventEditorPage> {
  late final TextEditingController title = TextEditingController(text: widget.editing?.title ?? '');
  late final TextEditingController location = TextEditingController(text: widget.editing?.location ?? '');
  late final TextEditingController notes = TextEditingController(text: widget.editing?.notes ?? '');
  late String day;
  late String last;
  late String start;
  late String end;
  late bool allDay;
  late String repeat;
  late String status;
  late int color;
  late List<int> reminders;
  PhoneCalendarInfo? target;
  bool titleError = false;
  bool saving = false;

  AppStore get store => widget.store;
  Lang get lang => store.lang;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    final nextHour = (DateTime.now().hour + 1) % 24;
    day = e?.date ?? widget.date ?? store.selected;
    last = e?.endDate ?? day;
    if (last.compareTo(day) < 0) last = day;
    allDay = e?.allDay ?? false;
    start = e?.startTime ?? _clockOf(nextHour, 0);
    end = e?.endTime ?? _clockOf(nextHour == 23 ? 23 : nextHour + 1, nextHour == 23 ? 59 : 0);
    repeat = e?.repeat ?? '';
    if (!repeatIds.contains(repeat)) repeat = '';
    status = e?.status ?? '';
    if (!eventStatuses.contains(status)) status = '';
    color = e?.color ?? 0;
    reminders = e == null ? [10] : List<int>.of(e.reminders);
    store.addListener(_onStore);
  }

  @override
  void dispose() {
    store.removeListener(_onStore);
    title.dispose();
    location.dispose();
    notes.dispose();
    super.dispose();
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  static String _clockOf(int hour, int minute) => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  static int _minutesOf(String clock) {
    final parts = clock.split(':').map(int.tryParse).toList();
    return (parts.first ?? 0) * 60 + (parts.length > 1 ? parts[1] ?? 0 : 0);
  }

  bool get badEnd => !allDay && last == day && end.compareTo(start) < 0;

  String _dayLabel(String iso) {
    final d = fromIso(iso);
    return '${d.day} ${monthsOf(lang)[d.month - 1]} ${d.year} (${weekdaysFull(lang)[d.weekday % 7]})';
  }

  Future<String?> _pickDay(String current) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: fromIso(current),
      firstDate: DateTime(calendarStartYear),
      lastDate: DateTime(calendarEndYear, 12, 31),
    );
    return picked == null ? null : isoOf(picked);
  }

  Future<String?> _pickTime(String current) async {
    final minutes = _minutesOf(current);
    final picked = await showTimePicker(context: context, initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60));
    return picked == null ? null : _clockOf(picked.hour, picked.minute);
  }

  Future<void> _startDay() async {
    final picked = await _pickDay(day);
    if (picked == null || !mounted) return;
    setState(() {
      final extra = (fromIso(last).difference(fromIso(day)).inHours / 24).round();
      day = picked;
      last = isoOf(addDays(fromIso(picked), extra));
    });
  }

  Future<void> _endDay() async {
    final picked = await _pickDay(last);
    if (picked == null || !mounted) return;
    setState(() => last = picked.compareTo(day) < 0 ? day : picked);
  }

  Future<void> _startTime() async {
    final picked = await _pickTime(start);
    if (picked == null || !mounted) return;
    setState(() {
      final length = _minutesOf(end) - _minutesOf(start);
      start = picked;
      if (last == day && length >= 0) {
        final moved = (_minutesOf(picked) + length).clamp(0, 24 * 60 - 1);
        end = _clockOf(moved ~/ 60, moved % 60);
      }
    });
  }

  Future<void> _endTime() async {
    final picked = await _pickTime(end);
    if (picked != null && mounted) setState(() => end = picked);
  }

  Future<T?> _choose<T>(String heading, List<(T, String, String?)> options, T current) => showDialog<T>(
        context: context,
        builder: (d) => SimpleDialog(
          title: Text(heading),
          children: [
            for (final (value, label, sub) in options)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text(label),
                subtitle: sub == null ? null : Text(sub),
                trailing: value == current ? Icon(Icons.check, color: Theme.of(d).colorScheme.primary) : null,
                onTap: () => Navigator.pop(d, value),
              ),
          ],
        ),
      );

  Future<void> _addReminder() async {
    final picked = await _choose<int>(
      t(lang, 'addReminder'),
      [for (final m in eventReminderChoices) if (!reminders.contains(m)) (m, reminderText(lang, m), null)],
      -1,
    );
    if (picked != null && mounted) setState(() => reminders = [...reminders, picked]..sort());
  }

  Future<void> _turnOnReminders() async {
    if (!store.notifyOn) await requestNotifications(store);
    if (!mounted) return;
    if (store.notifyOn) {
      store.setNotifyTasks(true);
    } else {
      showPermSnack(context, lang, 'notify', false);
    }
  }

  Future<void> _pickRepeat() async {
    final picked = await _choose<String>(
      t(lang, 'repeatLabel'),
      [for (final id in repeatIds) if (id != 'lunar' || target == null) (id, t(lang, repeatLabelKey(id)), null)],
      repeat,
    );
    if (picked != null && mounted) setState(() => repeat = picked);
  }

  Future<void> _pickStatus() async {
    final picked = await _choose<String>(t(lang, 'statusLabel'), [for (final s in eventStatuses) (s, t(lang, eventStatusKey(s)), null)], status);
    if (picked != null && mounted) setState(() => status = picked);
  }

  Future<void> _pickCalendar() async {
    var phone = const <PhoneCalendarInfo>[];
    if (phoneCalendarSupported) {
      if (await ensureCalendar(context, store)) {
        phone = [for (final c in await phoneCalendars()) if (c.writable) c];
      }
      if (!mounted) return;
    }
    final picked = await _choose<String>(
      t(lang, 'calendarLabel'),
      [
        ('', t(lang, 'appName'), t(lang, 'calendarAppSub')),
        for (final c in phone) (c.id, c.name, c.local ? t(lang, 'calendarLocalSub') : c.account),
      ],
      target?.id ?? '',
    );
    if (picked == null || !mounted) return;
    setState(() {
      target = phone.where((c) => c.id == picked).firstOrNull;
      if (target != null && repeat == 'lunar') repeat = '';
    });
  }

  Future<void> _pickColor() async {
    final primary = Theme.of(context).colorScheme.primary;
    final picked = await showDialog<int>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(t(lang, 'eventColorLabel')),
        content: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final value in eventColors)
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => Navigator.pop(d, value),
                child: CircleAvatar(
                  radius: 20,
                  backgroundColor: value == 0 ? primary : Color(value),
                  child: value == color
                      ? const Icon(Icons.check, color: Colors.white)
                      : value == 0
                          ? Icon(Icons.auto_awesome, size: 18, color: Theme.of(d).colorScheme.onPrimary)
                          : null,
                ),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) setState(() => color = picked);
  }

  Future<void> _openMap() async {
    final place = location.text.trim();
    final url = place.isEmpty ? 'https://maps.google.com' : 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(place)}';
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) SlideSnackBar.show(context, message: t(lang, 'mapFailed'), behavior: SnackBarBehavior.floating);
  }

  CalendarEvent? _draft() {
    final name = title.text.trim();
    if (name.isEmpty) return null;
    final text = notes.text.trim();
    return CalendarEvent(
      id: widget.editing?.id ?? newId(),
      kind: 'event',
      title: name,
      notes: text.isEmpty ? null : text,
      location: location.text.trim(),
      date: day,
      endDate: last == day ? null : last,
      allDay: allDay,
      startTime: allDay ? null : start,
      endTime: allDay ? null : end,
      repeat: repeat,
      status: status,
      color: color,
      reminders: List<int>.of(reminders),
    );
  }

  Future<void> _save() async {
    if (saving) return;
    final event = _draft();
    if (event == null) {
      setState(() => titleError = true);
      SlideSnackBar.show(context, message: t(lang, 'titleNeeded'), behavior: SnackBarBehavior.floating);
      return;
    }
    if (badEnd) {
      SlideSnackBar.show(context, message: t(lang, 'endBeforeStart'), behavior: SnackBarBehavior.floating);
      return;
    }
    final phone = target;
    if (phone == null) {
      if (widget.editing == null) {
        store.addEvent(event);
      } else {
        store.updateEvent(event);
      }
      Navigator.of(context).pop();
      return;
    }
    setState(() => saving = true);
    final ok = await saveToPhoneCalendar(event, phone.id);
    if (!mounted) return;
    if (!ok) {
      setState(() => saving = false);
      SlideSnackBar.show(context, message: t(lang, 'phoneFailed'), behavior: SnackBarBehavior.floating);
      return;
    }
    if (widget.editing != null) store.deleteEvent(widget.editing!.id);
    store.setPhonePrefs(on: true, hidden: [for (final id in store.phoneHidden) if (id != phone.id) id]);
    await refreshPhoneEvents(store);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(t(lang, 'confirmDelete')),
        actions: equalDialogActions([
          OutlinedButton(onPressed: () => Navigator.pop(d, false), style: dialogBtnStyle(), child: dlgLabel(t(lang, 'dontDelete'))),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            style: dialogBtnStyle(background: Theme.of(d).colorScheme.error, foreground: Theme.of(d).colorScheme.onError),
            child: dlgLabel(t(lang, 'delete')),
          ),
        ]),
      ),
    );
    if (ok != true || !mounted) return;
    store.deleteEvent(widget.editing!.id);
    Navigator.of(context).pop();
  }

  Widget _row(IconData? icon, String label, {String? sub, Widget? trailing, VoidCallback? onTap, Color? labelColor}) => ListTile(
        leading: icon == null ? const SizedBox(width: 24) : Icon(icon),
        title: Text(label, style: labelColor == null ? null : TextStyle(color: labelColor)),
        subtitle: sub == null ? null : Text(sub),
        trailing: trailing,
        onTap: onTap,
      );

  Widget _when(String iso, String clock, VoidCallback onDay, VoidCallback onTime, Color? tone) {
    final style = TextStyle(fontSize: 16, color: tone);
    return Padding(
      padding: const EdgeInsets.only(left: 56, right: 8),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: onDay, child: Text(_dayLabel(iso), style: style)),
            ),
          ),
          if (!allDay) TextButton(onPressed: onTime, child: Text(formatTime12(clock), style: style)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final error = cs.error;
    final phone = target;
    final remindersOff = reminders.isNotEmpty && phone == null && (!store.notifyOn || !store.notifyTasks);
    const pad = EdgeInsets.symmetric(horizontal: 16);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBarStyle(theme, cs.surface),
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: IconButton(icon: const Icon(Icons.arrow_back), tooltip: t(lang, 'cancel'), onPressed: () => Navigator.of(context).pop()),
          title: Text(t(lang, widget.editing == null ? 'newEvent' : 'editEvent')),
          actions: [IconButton(icon: const Icon(Icons.check), tooltip: t(lang, 'save'), onPressed: saving ? null : _save)],
        ),
        body: SafeArea(
          top: false,
          child: SlideSnackBarHost(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.only(top: 8, bottom: 16),
                  children: [
                    Padding(
                      padding: pad,
                      child: TextField(
                        controller: title,
                        autofocus: widget.editing == null,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) {
                          if (titleError) setState(() => titleError = false);
                        },
                        decoration: InputDecoration(hintText: t(lang, 'eventTitleHint'), errorText: titleError ? t(lang, 'titleNeeded') : null),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Padding(
                      padding: pad,
                      child: TextField(
                        controller: location,
                        decoration: InputDecoration(
                          hintText: t(lang, 'locationLabel'),
                          suffixIcon: IconButton(icon: Icon(Icons.location_on, color: cs.primary), tooltip: t(lang, 'openMap'), onPressed: _openMap),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Padding(
                      padding: pad,
                      child: TextField(
                        controller: notes,
                        minLines: 1,
                        maxLines: 5,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(hintText: t(lang, 'descriptionLabel')),
                      ),
                    ),
                    const Divider(height: 28),
                    SwitchListTile(
                      secondary: const Icon(Icons.schedule),
                      title: Text(t(lang, 'allDay')),
                      value: allDay,
                      onChanged: (v) => setState(() => allDay = v),
                    ),
                    _when(day, start, _startDay, _startTime, null),
                    _when(last, end, _endDay, _endTime, badEnd ? error : null),
                    const Divider(height: 24),
                    for (var i = 0; i < reminders.length; i++)
                      _row(
                        i == 0 ? Icons.notifications_outlined : null,
                        reminderText(lang, reminders[i]),
                        trailing: IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: t(lang, 'delete'),
                          onPressed: () => setState(() => reminders = [...reminders]..removeAt(i)),
                        ),
                      ),
                    if (reminders.length < eventReminderChoices.length)
                      _row(
                        reminders.isEmpty ? Icons.notifications_outlined : null,
                        t(lang, reminders.isEmpty ? 'addReminder' : 'addAnotherReminder'),
                        labelColor: cs.onSurfaceVariant,
                        onTap: _addReminder,
                      ),
                    if (allDay && reminders.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(72, 0, 16, 8),
                        child: Text(t(lang, 'allDayReminderHint'), style: theme.textTheme.bodySmall),
                      ),
                    if (remindersOff) ...[
                      InfoBanner(text: t(lang, 'remindersOffHint'), warning: true),
                      Center(child: TextButton(onPressed: _turnOnReminders, child: Text(t(lang, 'turnOnReminders')))),
                    ],
                    const Divider(height: 24),
                    _row(Icons.refresh, t(lang, repeatLabelKey(repeat)), onTap: _pickRepeat),
                    const Divider(height: 8),
                    _row(Icons.event_available_outlined, t(lang, eventStatusKey(status)), onTap: _pickStatus),
                    const Divider(height: 8),
                    _row(
                      Icons.calendar_month_outlined,
                      phone?.name ?? t(lang, 'appName'),
                      sub: phone == null ? t(lang, 'calendarAppSub') : (phone.local ? t(lang, 'calendarLocalSub') : phone.account),
                      onTap: _pickCalendar,
                    ),
                    if (phone == null || phone.local) ...[
                      const Divider(height: 8),
                      _row(
                        Icons.palette_outlined,
                        t(lang, 'eventColorLabel'),
                        trailing: CircleAvatar(radius: 14, backgroundColor: color == 0 ? cs.primary : Color(color)),
                        onTap: _pickColor,
                      ),
                    ],
                    const Divider(height: 8),
                    const SizedBox(height: 12),
                    Padding(
                      padding: pad,
                      child: Row(
                        children: [
                          Expanded(child: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: Text(t(lang, 'cancel')))),
                          const SizedBox(width: 10),
                          if (widget.editing != null) ...[
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(foregroundColor: error, side: BorderSide(color: error)),
                                onPressed: _delete,
                                child: Text(t(lang, 'delete')),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: FilledButton(
                              onPressed: saving ? null : _save,
                              child: saving
                                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                  : Text(t(lang, 'save')),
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
        ),
      ),
    );
  }
}
