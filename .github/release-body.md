## Changes log:
**Khmer Calendar V1.0.5.1:**

## Added:
- Windows: a new Khmer Calendar uninstaller with its own trash can icon, a progress bar, and success, failed, cancelled and "already uninstalled" messages.
- Windows uninstaller: "Another app is open" window with a "Force close as admin" checkbox.
- Windows uninstaller: a "Clean up leftovers" window when the app is gone but shortcuts, registry entries or saved data are still there.
- Weather: a city opens as a full screen page with its photo behind light see-through cards.
- Add city: each city shows a photo preview.
- Day view: sticky day header. Tap it to jump to the start of the day.
- Day wheel: day, month and year.
- Add widget (More): adds the widget to the home screen. The Today widget opens its edit screen first.

## Improved:
- Windows uninstaller: the last message now says the app was uninstalled successfully, including your user data when it was deleted.
- Windows uninstaller removes leftover registry entries (startup, notifications, Installed apps) and shortcuts.
- The updater, background service and uninstaller icons are drawn from SVG files during the build.
- Max width on wide screens: settings, week, day, years, tasks, tools, licenses, changelog, weather and the widget editor.
- Notifications: today, tomorrow, Sil day, holiday and task reminders all use the same short sentences. The last line gives the weekday, the date and the lunar day, for example "Sunday 13 Dec, 2026, 4 Kert Kadek". Nothing is sent on empty days.
- Web: theme color and splash follow the app surface.

## Fixed:
- Windows setup and Installed apps said version 1.0.5 instead of 1.0.5.1.
- Windows and Linux updater read version 1.0.5 instead of 1.0.5.1, so it always offered an update. It now reads version.txt, also on macOS. Version names can have any number of dots.
- Windows: a second Start menu shortcut appeared outside the Khmer Calendar folder.
- Portable Windows copy saved settings, reminders and events in Roaming app data instead of its userdata folder.
- Events list disappeared while pinching the calendar on wide screens.
- Events: the year button now follows the list while you scroll.
- English text said Silas day instead of Sil day.
- Task: Save with an empty title did nothing. The field border now turns red until you type.
- Windows uninstaller could not remove the app while the app or its background helper was running. It now closes them first and removes the autostart entry.
