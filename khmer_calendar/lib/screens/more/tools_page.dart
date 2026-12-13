import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../i18n.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets/overlay_page.dart';

class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key, required this.store});
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return WatchStore(
      store: store,
      builder: (context, store) {
        final lang = store.lang;
        final cs = Theme.of(context).colorScheme;
        return OverlayScaffold(
          title: t(lang, 'toolsTitle'),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ContentWidth(
                maxWidth: listMaxWidth,
                child: Material(
                  color: cs.surfaceContainer,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: const Icon(Icons.calculate),
                    title: Text(t(lang, 'calcTitle')),
                    subtitle: Text(t(lang, 'calcSub')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/tools/datecalculator'),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
