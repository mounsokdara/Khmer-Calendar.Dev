import 'package:flutter/material.dart';

import '../i18n.dart';
import '../screens/event_editor.dart';
import '../store.dart';
import 'task_sheet.dart';

class CreateButton extends StatelessWidget {
  const CreateButton({super.key, required this.store, this.date});
  final AppStore store;
  final String? date;

  @override
  Widget build(BuildContext context) {
    final lang = store.lang;
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.task_alt),
          onPressed: () => showTaskSheet(context, store: store, date: date),
          child: Text(t(lang, 'task')),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.event),
          onPressed: () => showEventEditor(context, store: store, date: date),
          child: Text(t(lang, 'eventKind')),
        ),
      ],
      builder: (context, menu, _) => IconButton(
        tooltip: t(lang, 'createNew'),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: const Icon(Icons.add),
      ),
    );
  }
}
