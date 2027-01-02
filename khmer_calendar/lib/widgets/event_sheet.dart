import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../calendar/recurrence.dart';
import '../custom_components/slide_snackbar.dart';
import '../dates.dart';
import '../i18n.dart';
import '../permissions.dart';
import '../phone_calendar.dart';
import '../screens/more/phone_calendar_page.dart';
import '../store.dart';
import 'dialog_actions.dart';
import 'sheet_kit.dart' show showAppSheet;
import 'task_sheet.dart' show repeatLabelKey;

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

Future<void> showEventSheet(BuildContext context, {required AppStore store, CalendarEvent? editing, String? date}) =>
    showAppSheet<void>(context, builder: (_) => EventSheet(store: store, editing: editing, date: date));

class EventSheet extends StatefulWidget {
  const EventSheet({super.key, required this.store, this.editing, this.date});
  final AppStore store;
  final CalendarEvent? editing;
  final String? date;

  @override
  State<EventSheet> createState() => _EventSheetState();
}

class _EventSheetState extends State<EventSheet> {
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

  Widget _when(String label, String iso, String clock, VoidCallback onDay, VoidCallback onTime, Color? tone) {
    final style = tone == null ? null : TextStyle(color: tone);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(_dayLabel(iso), style: style),
      trailing: allDay ? const Icon(Icons.event) : TextButton(onPressed: onTime, child: Text(formatTime12(clock), style: style)),
      onTap: onDay,
    );
  }

  Widget _dot(int value, Color primary) => Padding(
        padding: const EdgeInsets.only(right: 10),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => setState(() => color = value),
          child: CircleAvatar(
            radius: 16,
            backgroundColor: value == 0 ? primary : Color(value),
            child: value == color ? const Icon(Icons.check, size: 18, color: Colors.white) : null,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final error = cs.error;
    final phone = target;
    final remindersOff = reminders.isNotEmpty && phone == null && (!store.notifyOn || !store.notifyTasks);
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.75),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t(lang, widget.editing == null ? 'newEvent' : 'editEvent'), style: theme.textTheme.titleLarge),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: title,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) {
                          if (titleError) setState(() => titleError = false);
                        },
                        decoration: InputDecoration(hintText: t(lang, 'eventTitleHint'), errorText: titleError ? t(lang, 'titleNeeded') : null),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: location,
                        decoration: InputDecoration(
                          hintText: t(lang, 'locationLabel'),
                          suffixIcon: IconButton(icon: Icon(Icons.location_on, color: cs.primary), tooltip: t(lang, 'openMap'), onPressed: _openMap),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: notes,
                        minLines: 1,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(hintText: t(lang, 'descriptionLabel')),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(t(lang, 'allDay')),
                        value: allDay,
                        onChanged: (v) => setState(() => allDay = v),
                      ),
                      _when(t(lang, 'startDateLabel'), day, start, _startDay, _startTime, null),
                      _when(t(lang, 'endDateLabel'), last, end, _endDay, _endTime, badEnd ? error : null),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (var i = 0; i < reminders.length; i++)
                            InputChip(
                              avatar: const Icon(Icons.notifications_outlined, size: 18),
                              label: Text(reminderText(lang, reminders[i])),
                              deleteButtonTooltipMessage: t(lang, 'delete'),
                              onDeleted: () => setState(() => reminders = [...reminders]..removeAt(i)),
                            ),
                          if (reminders.length < eventReminderChoices.length)
                            ActionChip(
                              avatar: const Icon(Icons.add, size: 18),
                              label: Text(t(lang, reminders.isEmpty ? 'addReminder' : 'addAnotherReminder')),
                              onPressed: _addReminder,
                            ),
                        ],
                      ),
                      if (allDay && reminders.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(t(lang, 'allDayReminderHint'), style: theme.textTheme.bodySmall),
                        ),
                      if (remindersOff)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              Expanded(child: Text(t(lang, 'remindersOffHint'), style: TextStyle(color: error))),
                              TextButton(onPressed: _turnOnReminders, child: Text(t(lang, 'turnOnReminders'))),
                            ],
                          ),
                        ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        key: ValueKey('repeat-${phone?.id ?? ''}'),
                        initialValue: repeat,
                        isExpanded: true,
                        decoration: InputDecoration(labelText: t(lang, 'repeatLabel')),
                        items: [
                          for (final id in repeatIds)
                            if (id != 'lunar' || phone == null) DropdownMenuItem(value: id, child: Text(t(lang, repeatLabelKey(id)))),
                        ],
                        onChanged: (v) => setState(() => repeat = v ?? ''),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: status,
                        isExpanded: true,
                        decoration: InputDecoration(labelText: t(lang, 'statusLabel')),
                        items: [for (final id in eventStatuses) DropdownMenuItem(value: id, child: Text(t(lang, eventStatusKey(id))))],
                        onChanged: (v) => setState(() => status = v ?? ''),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(phone?.name ?? t(lang, 'appName')),
                        subtitle: Text(phone == null ? t(lang, 'calendarAppSub') : (phone.local ? t(lang, 'calendarLocalSub') : phone.account)),
                        trailing: const Icon(Icons.calendar_month_outlined),
                        onTap: _pickCalendar,
                      ),
                      if (phone == null || phone.local) ...[
                        Text(t(lang, 'eventColorLabel'), style: theme.textTheme.bodySmall),
                        const SizedBox(height: 6),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(children: [for (final value in eventColors) _dot(value, cs.primary)]),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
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
            ],
          ),
        ),
      ),
    );
  }
}
