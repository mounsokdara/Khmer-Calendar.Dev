## Changelog:
**Khmer Calendar V1.0.6:**

## Added:

### Today widget
- Fully customisable. You can choose which elements you want to display (date, real time clock, weather, countdown and events) and arrange them in any order you like.
- Clock: buttons for 24 hour, 12 hour and 12 hour AM/PM formats, in small, normal or large size. Show seconds is on by default.
- Date: only the weekday is large now. The lunar date line is now referred to as the Buddhist Era and the old Buddhist Era item (with the big day number and the extra weekday option) has been removed.
- Countdown: days until the next public holiday and the next Sil day.
- Look: set the opacity, text size and alignment, show/hide the title and choose what a tap will open.
- Each item is shown only once.
- Add widget (under More) will put a widget on your home screen. The Today widget will open its edit screen first.

### Calendar
- New Day view with an hour timeline and continuous up and down scrolling. The day header remains at the top and you can tap it to open that day.
- Ctrl (or Cmd) + mouse wheel to change the calendar view (i.e. pinch to change the view).
- Day wheel with day, month and year.

### Setup
- New step by step setup with animations. Each step says what it does and can be skipped, and a summary comes before you finish.
- The lists on the setup screen are flat, with no colored cards behind the rows.
- It asks for notifications and reminder types, phone calendar, background running, auto start, weather location, look and week start, sound, update reminder and widgets. Steps your device cannot use are left out.
- Run it again from Settings.

### Phone calendar (Android)
- Optional. Shows the events from the calendars on your phone (Google, Samsung and others) in the calendar, Today and Events screens. You can pick which calendars to show.
- Phone events can also appear in widgets and in the daily reminders. Both are off until you turn them on.
- Add Khmer holidays and Sil days to your phone calendar (this year and next). They stay on the phone and can be removed.
- Add a task to your phone calendar from the task sheet.

### Tasks
- Tasks now have a start date, end date, start time and end time.
- Repeat daily, weekly, monthly, yearly or by the Khmer lunar date. Reminders follow the repeat.

### Events
- The add button now opens a list: Task or Event.
- The Events tab has a My events list with every event you made.
- Events have a title, location with a map button, description, all day, start and end, several reminders, repeat, status and color.
- On Android an event can be saved into one of your phone calendars instead of the app.

### Weather
- A city now opens up as a full screen page with its photo behind light see-through cards.
- Add city shows a photo preview for each city.

### Android, updates and releases
- On Android the app name on the home screen is based on the app language (Khmer Calendar in English).
- Update reminders appear as a popup and a notification. You can toggle them on or off in setup or in Notifications.
- The F-Droid build has no installer permission. The update will simply open the F-Droid page (which won't be live until F-Droid have published the app).
- The release contains F-Droid APKs and additional CPU file names (arm64-v8a, armeabi-v7a and x86_64 are copies of arm64, arm32 and x64 respectively).

### Windows uninstaller
- A new Khmer Calendar uninstaller with its own trash can icon, progress bar and success/failed/cancelled/already uninstalled messages.
- An "Another app is open" window with a "Force close as admin" checkbox.
- A "Clean up leftovers" window in the case where the app is gone but there are still shortcuts, registry entries and saved data around.

## Improved:
- The app is now AGPL-3.0 licensed (see formatted license page).
- The desktop updaters and installers now support four part version names.
- Weather, the changelog and the About profile picture all show a placeholder layout whilst loading.
- The final message from the Windows uninstaller now states that the app has been uninstalled successfully and will include your user data if that has also been deleted.
- The Windows uninstaller will remove the leftover shortcuts and registry entries (startup, notifications, installed apps).
- The updater, background service and uninstaller icons are now drawn from SVG files as part of the build.
- Settings, Week, Day, Years, Tasks, Tools, Licences, Changelog, Weather and the Widget Editor all have a maximum width on wide screens.
- Today, tomorrow, Sil day, holiday and task notifications all use the same short lines. The final line will always be the weekday, date and lunar day (e.g. "Sunday 13 Dec, 2026, 4 Kert Kadek"). Nothing is sent on empty days.
- Online the theme colour is the same as the app surface.
- The web loading screen now looks like the app splash screen (app icon and a moving progress bar).
- The About and splash screens now display a new version label which includes the CPU type and platform.
- The "GitHub" button text is only visible in the Android app.
- "Haptics" is now called "Vibrate" and only shows on devices that can vibrate.
- Web sound has a new player made for iPhone. The silent switch still mutes it.
- The task sheet has Cancel, Delete and Save side by side.
- Chinese festivals are held every year and the public holiday status is for that year.
- The portable Windows version will save your settings, reminders and events in the userdata folder adjacent to the app.
- Switching between calendar views now has an animation.

## Fixed:
- Bottom sheets now open over the app's bottom bar, and their buttons stay clear of the Android navigation bar.
- The first day of the Khmer New Year was a day late in some years (e.g. 2020).
- The Khmer months and festivals no longer drift out of season in years distant from this one.
- Vassa starts the day after Asalha Puja. ASEAN Day is on the 8th of August and anniversaries no longer appear prior to their commencement.
- Invalid or extremely long events no longer get moved to another date or break the list.
- Calendar views retain your scroll position when you switch views or touch with two fingers.
- On wide screens the events list remains as you pinch the calendar.
- Alt + scroll no longer scrolls the page up and down.
- The web loading screen is no longer zoomed out on phones.
- Windows no longer gets a second Start menu shortcut outside of the Khmer Calendar folder.
- The year button in Events now follows the list as you scroll.
- English text now says Sil day rather than Silas day.
- Previously saving a task with an empty title had no effect at all. The field border now turns red until you've actually typed something.
- The Windows uninstaller would not allow the app to be uninstalled if it (or its background helper) was running. It now closes them first and then removes the autostart entry.
