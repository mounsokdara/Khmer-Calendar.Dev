## Changes log:
**Khmer Calendar V1.0.6:**
## Added:
- Rebuilt the Today widget. You choose which parts show (date, clock, weather, countdown, events) and drag them into the order you want.
- Widget clock: 24h, 12h and 12h AM/PM buttons, seconds on by default, small, normal or large size.
- The lunar date line in the widget is now called Buddhist Era. The big day number and the second weekday option are gone, so only the big weekday is left.
- Widget countdown to the next public holiday and the next Sil day.
- Widget look settings: opacity, text size, alignment, hiding the title, and what a tap opens.
- The widget no longer repeats items.
- More > Add widget puts the widget on your home screen. The Today widget opens its setup first.
- On Android, the home screen name follows the app language (Khmer Calendar in English).
- Day view with an hour timeline that scrolls continuously up and down. The day header stays at the top and opens that day when you tap it.
- Ctrl or Cmd + mouse wheel changes the calendar view, like a pinch.
- The F-Droid build has no installer permission, and its Update button opens the F-Droid page. That only works once F-Droid publishes the app.
- F-Droid APKs are in the release. Added extra CPU file names too: arm64-v8a, armeabi-v7a and x86_64 are copies of arm64, arm32 and x64.
- Update reminder as a popup and a notification, with a switch in setup and in Notifications.
- New Windows uninstaller with its own trash can icon and a progress bar. It shows messages for success, failed, cancelled and "already uninstalled". It also has an "Another app is open" window with a "Force close as admin" checkbox, and a "Clean up leftovers" window for when the app is gone but shortcuts, registry entries or saved data remain.
- Weather: a city opens full screen with its photo behind light see-through cards.
- Add city shows a photo preview.
- Day wheel with day, month and year.

## Improved:
- The license is AGPL-3.0, shown on a formatted license page.
- Version names with four parts work in the desktop updaters and installers.
- Weather, changelog and the About profile picture show a placeholder while loading.
- Uninstaller: the last message says the app was uninstalled successfully, including your user data if you deleted it. It also removes leftover registry entries (startup, notifications, Installed apps) and shortcuts.
- Updater, background service and uninstaller icons are drawn from SVG files at build time.
- Max width on wide screens for settings, week, day, years, tasks, tools, licenses, changelog, weather and the widget editor.
- Today, tomorrow, Sil day, holiday and task notifications use the same short sentences. The last line gives the weekday, date and lunar day, for example "Sunday 13 Dec, 2026, 4 Kert Kadek". Empty days send nothing.
- Web: the theme color follows the app surface, and the loading screen looks like the splash screen, with the app icon and a moving progress bar.
- About and splash show a new version label with CPU type and platform.
- The "GitHub" button text only appears on Android.
- Task sheet: Delete and Save sit side by side.
- Chinese festivals show in every year, and public holiday status follows the year.
- Portable Windows copy saves settings, reminders and events in the userdata folder next to the app.
- Switching calendar views has a new animation.
## Fixed:
- Khmer New Year's first day was a day late in some years, for example 2020.
- Khmer months and festivals drifted out of season in years far from today.
- Entering Vassa is the day after Asalha Puja, ASEAN Day is 8 August, and anniversaries don't show before they began.
- Invalid or very long events could move to another date or break the list.
- The calendar keeps your scroll position when you switch views or touch with two fingers.
- Wide screens: the events list stays visible while you pinch the calendar.
- Alt + scroll scrolled the page up and down.
- The web loading screen was zoomed out on phones.
- Windows: a second Start menu shortcut appeared outside the Khmer Calendar folder.
- Events: the year button follows the list while you scroll.
- English text said "Silas day" instead of "Sil day".
- Saving a task with an empty title did nothing. The field border now turns red until you type.
- The Windows uninstaller couldn't remove the app while it or its background helper was running. It now closes them first and removes the autostart entry.
