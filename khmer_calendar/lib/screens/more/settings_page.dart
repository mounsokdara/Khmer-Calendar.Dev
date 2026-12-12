import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../i18n.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets/overlay_page.dart';
import '../../widgets/sheets/language_sheet.dart';
import '../../widgets/sheets/week_start_sheet.dart';
import 'sounds_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.store});
  final AppStore store;

  static const _rowMax = 680.0;

  Widget _row(Widget tile) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _rowMax),
        child: tile,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WatchStore(
      store: store,
      builder: (context, store) {
        final lang = store.lang;
        final days = weekdaysFull(lang);
        return OverlayScaffold(
          title: t(lang, 'settingsTitle'),
          body: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              _row(ListTile(
                leading: const Icon(Icons.palette),
                title: Text(t(lang, 'themePageTitle')),
                subtitle: Text(t(lang, 'themePageSub')),
                onTap: () => context.push('/settings/theme'),
              )),
              _row(ListTile(
                leading: const Icon(Icons.notifications_outlined),
                title: Text(t(lang, 'notifyPageTitle')),
                subtitle: Text(t(lang, 'notifyPageSub')),
                onTap: () => context.push('/settings/notifications'),
              )),
              _row(ListTile(
                leading: const Icon(Icons.volume_up_outlined),
                title: Text(soundsAndVibrationTitle(lang)),
                subtitle: Text(soundsAndVibrationSub(lang)),
                onTap: () => context.push('/settings/sounds'),
              )),
              _row(ListTile(
                leading: const Icon(Icons.translate),
                title: Text(t(lang, 'language')),
                subtitle: Text(store.langPref == 'auto' ? t(lang, 'langAuto') : (store.langPref == 'km' ? 'ខ្មែរ' : 'English')),
                onTap: () => showLanguageSheet(context, store),
              )),
              _row(ListTile(
                leading: const Icon(Icons.view_week),
                title: Text(t(lang, 'weekStartsOn')),
                subtitle: Text(days[store.weekStartsOn]),
                onTap: () => showWeekStartSheet(context, store),
              )),
              _row(ListTile(
                leading: const Icon(Icons.verified_user),
                title: Text(t(lang, 'privacyTitle')),
                subtitle: Text(t(lang, 'privacySub')),
                onTap: () => context.push('/settings/privacy'),
              )),
              _row(ListTile(
                leading: const Icon(Icons.delete_sweep),
                title: Text(t(lang, 'clearTitle')),
                subtitle: Text(t(lang, 'clearSub')),
                onTap: () => context.push('/settings/clear'),
              )),
              if (kIsWeb)
                _row(ListTile(
                  leading: const Icon(Icons.install_mobile),
                  title: Text(t(lang, 'installerTitle')),
                  subtitle: Text(t(lang, 'installerSub')),
                  onTap: () => context.push('/download'),
                )),
            ],
          ),
        );
      },
    );
  }
}
