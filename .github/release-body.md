## Changes log:
**Khmer Calendar V1.0.5.1:**

## Added:
- Day view sticky day header: same UI as the day head in the list (day number, weekday, gregorian, lunar, sil mark, all-day chips), slides and fades in when that day scrolls past or when you open/jump into a day already focused on the hours, tap it to jump back to the start of the day
- Daily view title wheel includes day + month + year (not only month and year); the header title shows the day number
- In-app Add widget (More): requests a home-screen pin with a success callback; falls back to the system widget picker or home when pin is unsupported; widget data is synced before the pin

## Improvements:
- Content max width on large screens so the layout does not stretch awkwardly
- Segmented list groups only where a real section is needed; single-item groups on More/Tools use a normal in-list tile instead
- Web: browser theme-color and boot splash follow the app surface colour instead of a hard-coded red; navigation bar uses surface colours without a red tint band

# Important:
⚠️ If you have an older APK build (e.g., 1.0.4, 1.0.5), please uninstall the app and reinstall the latest APK build to update the app.

## Fixed:
- Web build: theme-color helper casts the boot element to HTMLElement so style updates compile
