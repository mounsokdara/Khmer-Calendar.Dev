## Changes log:
**Khmer Calendar V1.0.5.1:**

## Added:
- New Day view type in the grid menu: a full time line with hours and minutes, your timed tasks placed by their start and end time (side by side when they overlap), a live now line with the current time on today, all day items on top, and the days are one continuous vertical scroll (scroll down for the next day, up for the previous one)
- Day view sticky day header: same UI as the day head in the list (day number, weekday, gregorian, lunar, sil mark, all-day chips), slides and fades in when that day scrolls past or when you open/jump into a day already focused on the hours, tap it to jump back to the start of the day
- Daily view title wheel includes day + month + year (not only month and year); the header title shows the day number
- iPhone and iPad: Add to Home Screen support in Safari. Create shortcut now shows the exact Share > Add to Home Screen steps, and the app opens full screen with its own icon
- Android Today widget setup screen: when you add the widget (or reconfigure it on Android 12+) you get a full settings screen with a live preview. Tick what to show: real-time clock (12/24 hour, seconds, AM/PM), current weather (pick the city, high/low, condition), calendar date (Christian Era គ.ស, Buddhist Era ព.ស, weekday, lunar date, holiday name, big day number) and events (Holiday, other holidays, Sil day, Task, max items, days ahead, show time). Drag the handles to reorder the parts, plus background opacity, text size, alignment, title on/off and what a tap opens. Each widget keeps its own settings
- In-app Add widget (More): requests a home-screen pin with a success callback; falls back to the system widget picker or home when pin is unsupported; widget data is synced before the pin
- Hold Ctrl (Cmd on Mac) + mouse wheel: change the calendar grid (years, month, full month, week) like a pinch. Wheel up zooms in, wheel down zooms out

## Improvements:
- Grid switching is now a real morph, with no fade and no stacked layers: years to months resizes the month you are on and slowly adds the lunar line and events list, months to full screen slides the events list away while the grid resizes, full screen to weeks stretches the selected week into its day rows, weeks to day grows the selected day. Works with the menu, tap, finger pinch and Ctrl + wheel. Optimized: the parts that do not change are built once and only moved, so it stays smooth
- Ctrl + wheel no longer scrolls the page or changes months while you switch grids
- Content max width on large screens so the layout does not stretch awkwardly
- Segmented list groups only where a real section is needed; single-item groups on More/Tools use a normal in-list tile instead
- Web: browser theme-color and boot splash follow the app surface colour instead of a hard-coded red; navigation bar uses surface colours without a red tint band

# Important:
⚠️ If you have an older APK build (e.g., 1.0.4, 1.0.5), please uninstall the app and reinstall the latest APK build to update the app.

## Fixed:
- Android Today widget no longer goes blank after midnight: the date, lunar date and holiday are read from the saved days, so they stay correct even before the app opens
- Android build no longer fails when Maven Central answers 429 (too many requests): the build retries on network errors only
- Web build: theme-color helper casts the boot element to HTMLElement so style updates compile
