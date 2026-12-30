## Changes log:
**Khmer Calendar V1.0.6:**
## Added:
- The Today widget is rebuilt. Pick the parts you want (date, clock, weather, countdown, events) and drag them into your own order.
- Widget clock has buttons for 24h, 12h and 12h AM/PM. Seconds are on by default, and the clock can be small, normal or large.
- Widget date: the lunar date line is now called Buddhist Era. The big day number and the extra weekday option are gone, only the big weekday is left.
- Widget countdown shows how many days are left until the next public holiday and the next Sil day.
- Widget look: opacity, text size, alignment, hide the title, and choose what a tap opens.
- The widget no longer shows the same thing twice.
- Add widget (More) puts the widget on your home screen. The Today widget asks you to set it up first.
- Android home screen name follows the app language (Khmer Calendar in English).
- New Day view with an hour timeline that scrolls up and down without a break.
- Ctrl (or Cmd) + mouse wheel switches the calendar view, just like pinching.
- F-Droid build has no installer permission. Update opens the F-Droid page (it won't work until F-Droid publishes the app).
- F-Droid APKs are in the release now, plus extra CPU file names (arm64-v8a, armeabi-v7a and x86_64 are copies of arm64, arm32 and x64).
- Update reminder as a popup and a notification. You can switch it off in setup or in Notifications.
- Windows has a new uninstaller with its own trash can icon, a progress bar, and messages for success, failed, cancelled and already uninstalled.
- Uninstaller shows "Another app is open" with a "Force close as admin" checkbox.
- Uninstaller shows a "Clean up leftovers" window when the app is gone but shortcuts, registry entries or saved data are still around.
- Weather: a city opens as a full screen page, with its photo behind light see-through cards.
- Add city shows a photo preview for each city.
- Day view has a sticky day header. Tap it to open that day.
- Day wheel with day, month and year.

## Improved:
- The license is AGPL-3.0 now, on a properly formatted license page.
- Four-part version names work in the desktop updaters and installers.
- Weather, changelog and the About profile picture show a placeholder while loading.
- The uninstaller's last message says it worked, and mentions your user data if you deleted that too.
- The uninstaller also cleans leftover registry entries (startup, notifications, Installed apps) and shortcuts.
- Updater, background service and uninstaller icons are drawn from SVG files at build time.
- On wide screens, settings, week, day, years, tasks, tools, licenses, changelog, weather and the widget editor stop stretching past a max width.
- Notifications (today, tomorrow, Sil day, holiday, task) use the same short sentences. The last line has the weekday, date and lunar day, like "Sunday 13 Dec, 2026, 4 Kert Kadek". Empty days send nothing.
- Web: theme color matches the app surface.
- Web loading screen looks like the splash screen, with the app icon and a moving progress bar.
- About and splash have a new version label with CPU type and platform.
- The "GitHub" button text only shows in the Android app.
- Task sheet: Delete and Save sit side by side.
- Holidays: Chinese festivals show in every year, and public holiday status follows the year.
- Portable Windows copy keeps settings, reminders and events in the userdata folder next to the app.
- New animation when you switch calendar views.
## Fixed:
- Khmer New Year: the first day was a day late in some years, like 2020.
- Khmer months and festivals no longer drift out of season in years far from today.
- Events: Entering Vassa is the day after Asalha Puja, ASEAN Day is 8 August, and anniversaries don't show before they started.
- Invalid or very long events no longer jump to another date or break the list.
- Calendar views keep your scroll position when you switch or touch with two fingers.
- Wide screens: the events list stays put while you pinch the calendar.
- Alt + scroll no longer scrolls the page up and down.
- The web loading screen isn't zoomed out on phones anymore.
- Windows: a second Start menu shortcut showed up outside the Khmer Calendar folder.
- Events: the year button follows the list while you scroll.
- English text said "Silas day" instead of "Sil day".
- Task: Save with an empty title did nothing. Now the field border turns red until you type.
- The Windows uninstaller couldn't remove the app while it or its background helper was running. It closes them first now and removes the autostart entry.
