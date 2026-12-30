## Changes log:
**Khmer Calendar V1.0.6:**
## Added:
- Today widget: rewritten and fully customizable. Pick, switch on and reorder its parts: date, real-time clock, weather, countdown and events.
- Today widget clock: time format buttons 24h, 12h and 12h AM/PM. Show seconds is on by default. Clock size small, normal or large.
- Today widget date: only the big weekday is large now. The lunar date line is renamed Buddhist Era, and the old Buddhist Era item, big day number and extra weekday option are removed.
- Today widget countdown: days left to the next public holiday and the next Sil day.
- Today widget look: opacity, text size, alignment, title on or off, and what a tap opens.
- Today widget: no item is shown twice.
- Android: the app name on the home screen follows the app language (Khmer Calendar in English).
- Day view: a new calendar view with an hour timeline and continuous up and down scroll.
- Ctrl (or Cmd) + mouse wheel changes the calendar view, like a pinch.
- F-Droid build: no installer permission. Update opens the F-Droid page (not live until F-Droid publishes the app).
- F-Droid APKs in the release, and extra CPU file names (arm64-v8a, armeabi-v7a, x86_64 are copies of arm64, arm32, x64).
- Update reminder: a popup and a notification, with a switch in setup and in Notifications.
- Windows: a new Khmer Calendar uninstaller with its own trash can icon, a progress bar, and success, failed, cancelled and "already uninstalled" messages.
- Windows uninstaller: "Another app is open" window with a "Force close as admin" checkbox.
- Windows uninstaller: a "Clean up leftovers" window when the app is gone but shortcuts, registry entries or saved data are still there.
- Weather: a city opens as a full screen page with its photo behind light see-through cards.
- Add city: each city shows a photo preview.
- Day view: sticky day header. Tap it to open that day.
- Day wheel: day, month and year.
- Add widget (More): adds the widget to the home screen. The Today widget opens its edit screen first.

## Improved:
- The app license is now AGPL-3.0, shown on a formatted license page.
- Version names with four parts work in the desktop updaters and installers.
- Weather, changelog and the About profile picture: placeholder layout while loading.
- Windows uninstaller: the last message now says the app was uninstalled successfully, including your user data when it was deleted.
- Windows uninstaller removes leftover registry entries (startup, notifications, Installed apps) and shortcuts.
- The updater, background service and uninstaller icons are drawn from SVG files during the build.
- Max width on wide screens: settings, week, day, years, tasks, tools, licenses, changelog, weather and the widget editor.
- Notifications: today, tomorrow, Sil day, holiday and task reminders all use the same short sentences. The last line gives the weekday, the date and the lunar day, for example "Sunday 13 Dec, 2026, 4 Kert Kadek". Nothing is sent on empty days.
- Web: theme color follows the app surface.
- Web: the loading screen now looks like the app splash screen, with the app icon and a moving progress bar.
- About and splash show a new version label with CPU type and platform.
- "GitHub" button text shows only in the Android app.
- Task sheet: Delete and Save are side by side.
- Holidays: Chinese festivals show in every year, and public holiday status follows the year.
- Portable Windows copy saves settings, reminders and events in the userdata folder next to the app.
- Calendar: new animation when switching views.
## Fixed:
- Khmer New Year: the first day was one day late in some years, for example 2020.
- Calendar: Khmer months and festivals no longer drift out of season in years far from today.
- Events: Entering Vassa is the day after Asalha Puja, ASEAN Day is 8 August, and anniversaries are not listed before they began.
- Events: invalid or very long events no longer move to another date or break the list.
- Calendar: views keep your scroll position when you switch or touch with two fingers.
- Wide screens: the events list stays while you pinch the calendar.
- Alt + scroll no longer scrolls the page up and down.
- Web: the loading screen is no longer zoomed out on phones.
- Windows: a second Start menu shortcut appeared outside the Khmer Calendar folder.
- Events: the year button now follows the list while you scroll.
- English text said Silas day instead of Sil day.
- Task: Save with an empty title did nothing. The field border now turns red until you type.
- Windows uninstaller could not remove the app while the app or its background helper was running. It now closes them first and removes the autostart entry.
