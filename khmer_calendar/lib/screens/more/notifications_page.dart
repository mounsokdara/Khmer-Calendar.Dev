import 'package:flutter/material.dart';

import '../../i18n.dart';
import '../../permissions.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets/overlay_page.dart';
import '../../widgets/sheet_kit.dart';
import '../../widgets/sil_mark.dart';

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key, required this.store});
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return WatchStore(
      store: store,
      builder: (context, store) {
        final lang = store.lang;

        Future<void> toggle(bool v, void Function(bool) set) async {
          if (v && !store.notifyOn) {
            final ok = await requestNotifications(store);
            if (!ok && context.mounted) {
              await promptIfDenied(store, context: context, kind: 'notify', allowed: notificationsAllowed);
            }
            if (!store.notifyOn) return;
          }
          set(v);
        }

        return OverlayScaffold(
          title: t(lang, 'notifyPageTitle'),
          body: ListView(
            padding: const EdgeInsets.symmetric(vertical: 16),
            children: [
              PageIntro(text: t(lang, 'notifyIntro'), icon: Icons.notifications_active_outlined),
              if (!store.notifyOn)
                InfoBanner(text: t(lang, 'notifyOffBanner'), icon: Icons.notifications_off_outlined, warning: true),
              ContentWidth(
                maxWidth: listMaxWidth,
                child: Column(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(Icons.system_update_outlined),
                      title: Text(t(lang, 'remindUpdates')),
                      subtitle: Text(t(lang, 'remindUpdatesSub')),
                      value: store.remindUpdates,
                      onChanged: store.setRemindUpdates,
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.wb_sunny_outlined),
                      title: Text(t(lang, 'remindDaily')),
                      subtitle: Text(t(lang, 'remindDailySub')),
                      value: store.notifyDaily,
                      onChanged: (v) => toggle(v, store.setNotifyDaily),
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.flag_outlined),
                      title: Text(t(lang, 'remindPublic')),
                      subtitle: Text(t(lang, 'remindPublicSub')),
                      value: store.notifyPublic,
                      onChanged: (v) => toggle(v, store.setNotifyPublic),
                    ),
                    SwitchListTile(
                      secondary: Icon(Icons.event_outlined, color: religiousColor),
                      title: Text(t(lang, 'remindOthers')),
                      subtitle: Text(t(lang, 'remindOthersSub')),
                      value: store.notifyOthers,
                      onChanged: (v) => toggle(v, store.setNotifyOthers),
                    ),
                    SwitchListTile(
                      secondary: const SilMark(size: 24),
                      title: Text(t(lang, 'remindSil')),
                      subtitle: Text(t(lang, 'remindSilSub')),
                      value: store.notifySil,
                      onChanged: (v) => toggle(v, store.setNotifySil),
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.task_alt),
                      title: Text(t(lang, 'remindTasks')),
                      subtitle: Text(t(lang, 'remindTasksSub')),
                      value: store.notifyTasks,
                      onChanged: (v) => toggle(v, store.setNotifyTasks),
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.event_available_outlined),
                      title: Text(t(lang, 'remindTomorrow')),
                      subtitle: Text(t(lang, 'remindTomorrowSub')),
                      value: store.notifyTomorrow,
                      onChanged: (v) => toggle(v, store.setNotifyTomorrow),
                    ),
                    if (store.notifyTomorrow)
                      Padding(
                        padding: const EdgeInsets.only(left: 12, right: 12, bottom: 8),
                        child: Column(
                          children: [
                            for (final o in <(String, bool, void Function(bool))>[
                              ('tomorrowOptTasks', store.tomorrowTasks, store.setTomorrowTasks),
                              ('tomorrowOptHolidays', store.tomorrowHolidays, store.setTomorrowHolidays),
                              ('tomorrowOptLunar', store.tomorrowLunar, store.setTomorrowLunar),
                            ])
                              CheckboxListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                                controlAffinity: ListTileControlAffinity.leading,
                                title: Text(t(lang, o.$1)),
                                value: o.$2,
                                onChanged: (v) => o.$3(v ?? false),
                              ),
                          ],
                        ),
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
