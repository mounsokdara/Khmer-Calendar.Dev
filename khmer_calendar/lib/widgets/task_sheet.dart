import 'package:flutter/material.dart';

import '../calendar/recurrence.dart';
import '../custom_components/slide_snackbar.dart';
import '../dates.dart';
import '../i18n.dart';
import '../phone_calendar.dart';
import '../store.dart';
import 'dialog_actions.dart';
import 'event_sheet.dart';

String repeatLabelKey(String repeat) => switch (repeat) {
      'daily' => 'repeatDaily',
      'weekly' => 'repeatWeekly',
      'monthly' => 'repeatMonthly',
      'yearly' => 'repeatYearly',
      'lunar' => 'repeatLunar',
      _ => 'repeatNone',
    };

void openEvent(BuildContext context, AppStore store, String id) {
  if (isPhoneEventId(id)) {
    openPhoneEvent(id);
    return;
  }
  final ev = store.events.where((e) => e.id == id).firstOrNull;
  if (ev == null) return;
  if (ev.isEvent) {
    showEventSheet(context, store: store, editing: ev);
  } else {
    showTaskSheet(context, store: store, editing: ev);
  }
}

String _clock(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

TimeOfDay _timeOf(String clock, TimeOfDay fallback) {
  final parts = clock.split(':').map(int.tryParse).toList();
  if (parts.length < 2 || parts[0] == null || parts[1] == null) return fallback;
  return TimeOfDay(hour: parts[0]!, minute: parts[1]!);
}

Future<String?> _pickDay(BuildContext context, String current) async {
  final picked = await showDatePicker(
    context: context,
    initialDate: fromIso(current),
    firstDate: DateTime(calendarStartYear),
    lastDate: DateTime(calendarEndYear, 12, 31),
  );
  return picked == null ? null : isoOf(picked);
}

Future<void> showTaskSheet(
  BuildContext context, {
  required AppStore store,
  CalendarEvent? editing,
  String? date,
}) async {
  final lang = store.lang;
  final title = TextEditingController(text: editing != null ? [editing.title, if ((editing.notes ?? '').isNotEmpty) editing.notes].join('\n') : '');
  var day = editing?.date ?? date ?? store.selected;
  var last = editing?.endDate ?? day;
  if (last.compareTo(day) < 0) last = day;
  var allDay = editing?.allDay ?? true;
  var start = editing?.startTime ?? '09:00';
  var end = editing?.endTime ?? '';
  var repeat = editing?.repeat ?? '';
  if (!repeatIds.contains(repeat)) repeat = '';
  var reminderDate = editing?.reminderDate ?? '';
  var reminderTime = editing?.reminderTime ?? '';
  final done = editing?.done ?? false;
  var titleError = false;

  bool badEnd() => !allDay && end.isNotEmpty && last == day && end.compareTo(start) <= 0;

  CalendarEvent? draft() {
    final raw = title.text.replaceAll('\r\n', '\n').trim();
    if (raw.isEmpty) return null;
    final n = raw.indexOf('\n');
    final ttl = n == -1 ? raw : raw.substring(0, n).trim();
    final notes = n == -1 ? '' : raw.substring(n + 1);
    return CalendarEvent(
      id: editing?.id ?? newId(),
      title: ttl,
      notes: notes.isEmpty ? null : notes,
      date: day,
      endDate: last == day ? null : last,
      allDay: allDay,
      startTime: allDay ? null : start,
      endTime: allDay || end.isEmpty ? null : end,
      reminderDate: reminderDate,
      reminderTime: reminderTime,
      done: done,
      repeat: repeat,
    );
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (ctx) {
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom + MediaQuery.paddingOf(ctx).bottom, left: 20, right: 20, top: 8),
        child: StatefulBuilder(
          builder: (ctx, setSt) {
            final error = Theme.of(ctx).colorScheme.error;
            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(editing == null ? t(lang, 'createTask') : t(lang, 'task'), style: Theme.of(ctx).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  TextField(
                    controller: title,
                    maxLines: 3,
                    onChanged: (_) {
                      if (titleError) setSt(() => titleError = false);
                    },
                    decoration: InputDecoration(
                      hintText: t(lang, 'titlePlaceholder'),
                      enabledBorder: titleError ? _redBorder(ctx) : null,
                      focusedBorder: titleError ? _redBorder(ctx) : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(t(lang, 'startDateLabel')),
                    subtitle: Text(day),
                    trailing: const Icon(Icons.event),
                    onTap: () async {
                      final picked = await _pickDay(ctx, day);
                      if (picked == null) return;
                      setSt(() {
                        final extra = fromIso(last).difference(fromIso(day)).inHours;
                        day = picked;
                        last = isoOf(addDays(fromIso(picked), (extra / 24).round()));
                      });
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(t(lang, 'endDateLabel')),
                    subtitle: Text(last),
                    trailing: const Icon(Icons.event),
                    onTap: () async {
                      final picked = await _pickDay(ctx, last);
                      if (picked != null) setSt(() => last = picked.compareTo(day) < 0 ? day : picked);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(t(lang, 'allDay')),
                    value: allDay,
                    onChanged: (v) => setSt(() => allDay = v),
                  ),
                  if (!allDay) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(t(lang, 'startTimeLabel')),
                      subtitle: Text(formatTime12(start)),
                      trailing: const Icon(Icons.schedule),
                      onTap: () async {
                        final picked = await showTimePicker(context: ctx, initialTime: _timeOf(start, const TimeOfDay(hour: 9, minute: 0)));
                        if (picked != null) setSt(() => start = _clock(picked));
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(t(lang, 'endTimeLabel')),
                      subtitle: end.isEmpty ? null : Text(formatTime12(end), style: badEnd() ? TextStyle(color: error) : null),
                      trailing: end.isEmpty
                          ? const Icon(Icons.schedule)
                          : IconButton(icon: const Icon(Icons.clear), onPressed: () => setSt(() => end = '')),
                      onTap: () async {
                        final picked = await showTimePicker(context: ctx, initialTime: _timeOf(end.isEmpty ? start : end, const TimeOfDay(hour: 10, minute: 0)));
                        if (picked != null) setSt(() => end = _clock(picked));
                      },
                    ),
                  ],
                  const SizedBox(height: 4),
                  DropdownButtonFormField<String>(
                    initialValue: repeat,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: t(lang, 'repeatLabel'),
                      helperText: repeat.isEmpty ? null : t(lang, 'repeatDoneHint'),
                      helperMaxLines: 2,
                    ),
                    items: [
                      for (final id in repeatIds) DropdownMenuItem(value: id, child: Text(t(lang, repeatLabelKey(id)))),
                    ],
                    onChanged: (v) => setSt(() => repeat = v ?? ''),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(t(lang, 'addReminder')),
                    subtitle: reminderDate.isEmpty ? null : Text('$reminderDate ${reminderTime.isEmpty ? '' : formatTime12(reminderTime)}'),
                    trailing: reminderDate.isEmpty ? null : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => setSt(() {
                        reminderDate = '';
                        reminderTime = '';
                      }),
                    ),
                    onTap: () async {
                      final picked = await _pickDay(ctx, reminderDate.isEmpty ? day : reminderDate);
                      if (picked == null || !ctx.mounted) return;
                      final tm = await showTimePicker(context: ctx, initialTime: TimeOfDay.now());
                      if (!ctx.mounted) return;
                      setSt(() {
                        reminderDate = picked;
                        if (tm != null) reminderTime = _clock(tm);
                      });
                    },
                  ),
                  if (phoneCalendarSupported) ...[
                    const SizedBox(height: 4),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final ev = draft();
                        if (ev == null || badEnd()) {
                          setSt(() => titleError = ev == null);
                          return;
                        }
                        final ok = await sendToPhoneCalendar(ev);
                        if (!ok && ctx.mounted) {
                          SlideSnackBar.show(ctx, message: t(lang, 'phoneFailed'), behavior: SnackBarBehavior.floating);
                        }
                      },
                      icon: const Icon(Icons.send_to_mobile),
                      label: Text(t(lang, 'sendToPhone')),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: Text(t(lang, 'cancel')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (editing != null) ...[
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: error,
                              side: BorderSide(color: error),
                            ),
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: ctx,
                                builder: (d) => AlertDialog(
                                  title: Text(t(lang, 'confirmDelete')),
                                  actions: equalDialogActions([
                                    OutlinedButton(
                                      onPressed: () => Navigator.pop(d, false),
                                      style: dialogBtnStyle(),
                                      child: dlgLabel(t(lang, 'dontDelete')),
                                    ),
                                    FilledButton(
                                      onPressed: () => Navigator.pop(d, true),
                                      style: dialogBtnStyle(
                                        background: Theme.of(d).colorScheme.error,
                                        foreground: Theme.of(d).colorScheme.onError,
                                      ),
                                      child: dlgLabel(t(lang, 'delete')),
                                    ),
                                  ]),
                                ),
                              );
                              if (ok == true) {
                                store.deleteEvent(editing.id);
                                if (ctx.mounted) Navigator.pop(ctx);
                              }
                            },
                            child: Text(t(lang, 'delete')),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            final ev = draft();
                            if (ev == null) {
                              setSt(() => titleError = true);
                              return;
                            }
                            if (badEnd()) return;
                            if (editing == null) {
                              store.addEvent(ev);
                            } else {
                              store.updateEvent(ev);
                            }
                            Navigator.pop(ctx);
                          },
                          child: Text(t(lang, 'save')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        ),
      );
    },
  );
}

OutlineInputBorder _redBorder(BuildContext context) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: Theme.of(context).colorScheme.error, width: 2),
    );
