## Changes log:
**Khmer Calendar V1.0.6:**
## Added:
- Today widget got a full rewrite. Turn parts on/off (date, clock, weather, countdown, events) and drag them around to reorder.
- Clock: 24h / 12h / 12h AM/PM buttons. Seconds on by default. Small, normal or large size.
- Lunar date line in the widget is called Buddhist Era now. Big day number and the second weekday option are removed, only big weekday stays.
- Countdown to the next public holiday and next Sil day.
- Opacity, text size, alignment, hide title, and pick what tapping the widget opens.
- No more duplicate items in the widget.
- More > Add widget puts it on your home screen. Today widget opens its setup first.
- Android: home screen app name follows the app language (Khmer Calendar in English).
- Day view with an hour timeline, scrolls up and down continuously. Header sticks, tap it to open that day.
- Ctrl/Cmd + mouse wheel changes the calendar view, same as a pinch.
- F-Droid build: no installer permission, and Update opens the F-Droid page (won't work until F-Droid actually publishes the app).
- F-Droid APKs are attached to the release. Also added extra CPU file names: arm64-v8a, armeabi-v7a and x86_64 are just copies of arm64, arm32 and x64.
- Update reminder, popup plus notification. Switch is in setup and in Notifications.
- Windows: new uninstaller with its own trash can icon, progress bar, and messages for success, failed, cancelled and already uninstalled.
- Uninstaller: "Another app is open" window with a "Force close as admin" checkbox.
- Uninstaller: "Clean up leftovers" window for when the app is gone but shortcuts, registry entries or saved data are still there.
- Weather: city opens full screen with its photo behind light see-through cards.
- Add city shows a photo preview.
- Day wheel (day, month, year).

## Improved:
- License is AGPL-3.0, with a formatted license page.
- Four-part version names work in the desktop updaters and installers.
- Placeholders while loading in weather, changelog and the About profile picture.
- Uninstaller's last message says it was uninstalled successfully, user data included if you deleted it.
- Uninstaller also removes leftover registry entries (startup, notifications, Installed apps) and shortcuts.
- Updater, background service and uninstaller icons come from SVG files at build time.
- Max width on wide screens for settings, week, day, years, tasks, tools, licenses, changelog, weather and the widget editor.
- Notification text is shorter and the same for today, tomorrow, Sil day, holiday and task. Last line = weekday, date, lunar day, e.g. "Sunday 13 Dec, 2026, 4 Kert Kadek". Empty days send nothing.
- Web: theme color follows the app surface.
- Web loading screen looks like the splash (app icon + moving progress bar).
- New version label on About and splash with CPU type and platform.
- "GitHub" button text only on Android.
- Task sheet: Delete and Save next to each other.
- Chinese festivals show in every year, public holiday status follows the year.
- Portable Windows copy saves settings, reminders and events in the userdata folder next to the app.
- Animation when switching calendar views.
## Fixed:
- Khmer New Year first day was a day late in some years (2020 for example).
- Khmer months and festivals drifted out of season in years far from today. Fixed.
- Entering Vassa is the day after Asalha Puja, ASEAN Day is 8 August, anniversaries don't appear before they started.
- Broken or very long events could jump to another date or break the list.
- Calendar keeps your scroll position when you switch views or touch with two fingers.
- Wide screens: events list stays while you pinch the calendar.
- Alt + scroll was scrolling the page up and down.
- Web loading screen was zoomed out on phones.
- Windows: extra Start menu shortcut outside the Khmer Calendar folder.
- Events: year button follows the list when you scroll.
- "Silas day" in the English text, should be "Sil day".
- Saving a task with an empty title did nothing. Field border goes red now until you type something.
- Windows uninstaller failed if the app or its background helper was still running. It closes them first now and removes the autostart entry.
