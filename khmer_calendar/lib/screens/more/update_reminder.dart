import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../net.dart';
import '../../reminders.dart' show showNowNotification;
import '../../store.dart';
import '../../web_refresh.dart';
import 'release_notes.dart';
import 'update.dart' show inAppUpdateSupported;
import 'update_checker.dart';
import 'update_ui.dart' show runInAppUpdateCheck;

bool _checkedThisLaunch = false;

String _s(bool km, String khmer, String english) => km ? khmer : english;

/// Once per launch: if a newer version exists and "Remind me every new update" is on,
/// send a system notification (once per version) and show the update popup.
Future<void> maybeRemindUpdate(BuildContext context, AppStore store) async {
  if (_checkedThisLaunch || !store.remindUpdates || NetStatus.isOffline) return;
  _checkedThisLaunch = true;
  UpdateInfo? info;
  try {
    info = kIsWeb ? await checkForWebUpdate() : await checkForAppUpdate();
  } catch (_) {
    return;
  }
  if (info == null || !store.remindUpdates) return;
  final body = await _releaseBody(info.version);
  final km = store.lang.name != 'en';

  final key = '${info.version}+${info.build ?? 0}';
  if (store.notifyOn && store.updateNotifiedFor != key) {
    store.setUpdateNotifiedFor(key);
    await showNowNotification(
      'update-$key',
      _s(km, 'រកឃើញកំណែថ្មី', 'New Update Found'),
      _versionLine(km, info),
    );
  }
  if (!context.mounted) return;
  await _showDialog(context, store, info, body, km);
}

String _versionLine(bool km, UpdateInfo info) {
  final build = info.build;
  if (build == null) return '${_s(km, 'កំណែ', 'Version')}: ${info.version}';
  return '${_s(km, 'កំណែ', 'Version')}: ${info.version}, ${_s(km, 'លេខបង្កើត', 'Build Number')}: $build';
}

Future<String> _releaseBody(String version) async {
  try {
    final feed = await ReleaseNotes.load();
    String clean(String tag) => tag.replaceFirst(RegExp(r'^[vV]'), '');
    for (final r in feed.releases) {
      if (clean(r.tag) == version) return _plain(r.body);
    }
    if (feed.releases.isNotEmpty) return _plain(feed.releases.first.body);
  } catch (_) {}
  return '';
}

/// Release notes are markdown, so drop the marks and keep plain lines.
String _plain(String md) => md.replaceAll('**', '').replaceAll(RegExp(r'^#+\s*', multiLine: true), '').trim();

Future<void> _showDialog(BuildContext context, AppStore store, UpdateInfo info, String body, bool km) async {
  var never = false;
  final go = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text(_s(km, 'រកឃើញកំណែថ្មី', 'New Update Found')),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_versionLine(km, info), style: const TextStyle(fontWeight: FontWeight.w700)),
              if (body.isNotEmpty) ...[
                const SizedBox(height: 12),
                Flexible(child: SingleChildScrollView(child: Text(body))),
              ],
              const SizedBox(height: 8),
              CheckboxListTile(
                value: never,
                onChanged: (v) => setLocal(() => never = v ?? false),
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(_s(km, 'កុំបង្ហាញម្តងទៀត', 'Never show this again')),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: Text(never ? _s(km, 'ទេ កុំបង្ហាញទៀត', 'NO NEVER BRO') : _s(km, 'ទេ ទុកសិន', 'nah maybe Later')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(_s(km, 'ធ្វើបច្ចុប្បន្នភាពឥឡូវនេះ!!', 'YES UPDATE NOW!!')),
          ),
        ],
      ),
    ),
  );
  if (go == true) {
    if (kIsWeb) {
      await cleanAndReloadWeb();
    } else if (inAppUpdateSupported) {
      if (context.mounted) await runInAppUpdateCheck(context, store.lang);
    } else {
      await openLatestRelease(info.url);
    }
    return;
  }
  if (never) store.setRemindUpdates(false);
}
