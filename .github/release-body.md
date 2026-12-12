## Changes log:
**Khmer Calendar V1.0.5.1:**

## Added:
- New Day view type in the grid menu: a full time line with hours and minutes, your timed tasks placed by their start and end time (side by side when they overlap), a live now line with the current time on today, all day items on top, and the days are one continuous vertical scroll (scroll down for the next day, up for the previous one)
- iPhone and iPad: Add to Home Screen support in Safari. Create shortcut now shows the exact Share > Add to Home Screen steps, and the app opens full screen with its own icon
- Hold Ctrl (Cmd on Mac) + mouse wheel: change the calendar grid (years, month, full month, week) like a pinch. Wheel up zooms in, wheel down zooms out

## Improvements:
- Grid switching is now a real morph, with no fade and no stacked layers: years to months resizes the month you are on and slowly adds the lunar line and events list, months to full screen slides the events list away while the grid resizes, full screen to weeks stretches the selected week into its day rows, weeks to day grows the selected day. Works with the menu, tap, finger pinch and Ctrl + wheel. Optimized: the parts that do not change are built once and only moved, so it stays smooth
- Ctrl + wheel no longer scrolls the page or changes months while you switch grids

# Important:
⚠️ If you have an older APK build (e.g., 1.0.4, 1.0.5), please uninstall the app and reinstall the latest APK build to update the app.

## Fixed:
- Android build no longer fails when Maven Central answers 429 (too many requests): the build retries on network errors only
