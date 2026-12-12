# Changelog — 2026-12-12

## Day view
- Sticky day header reuses the same in-list day head UI (number, weekday, gregorian, lunar, sil, all-day)
- Sticky appears on open/jump as well as scroll (not only after the user scrolls)
- Sticky bar animates in/out (slide + fade) and is tappable to jump to the start of that day
- Daily-view title wheel includes **day + month + year**; header title shows the day number

## Home screen widgets
- In-app “Add widget” uses `requestPinAppWidget` with a success callback
- Fallback to the system widget picker (and home screen) when pin is unsupported
- Widget data is synced before requesting a pin

## Layout & lists
- Content max width (`720`) so large screens do not stretch the UI awkwardly
- Segmented list groups reduced: single-tile groups merged or replaced with normal in-list tiles (More, Tools)

## Web
- Browser `theme-color` and boot splash follow the active app surface colour instead of a hard-coded red
- Navigation bar / rail use surface colours (no red band under the tab bar)

## Files touched (high level)
- `calendar_views.dart`, `calendar.dart`, `wheel_picker.dart`, `i18n.dart`
- `MainActivity.kt` (pin widget)
- `more_page.dart`, `tools_page.dart`, `shell.dart`, `theme.dart`
- `web/index.html`, `web_theme_color_*.dart`, `main.dart`
