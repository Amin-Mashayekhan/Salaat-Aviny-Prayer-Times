# Changelog

All notable changes to this project are written here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.2.0] - 2026-12-10

### Added
- A real azan: the default azan of every prayer is now a recording instead of the short melody. If
  you never chose a sound of your own, you hear it from this version on.
- The first-run page has a "Choose your own azan" button (on Windows, Linux and macOS): the file you
  pick becomes the azan of all five prayers, and you can still change each prayer in the settings.
- Alerts for sunrise, sunset and Islamic midnight. Each has what an azan has: its own switch, sound
  (the melody, or a file of yours), volume and preview in Settings > Azan, and a reminder some minutes
  before it in Settings > Reminders. All three are off until you turn them on. The quick mute silences
  them; the master azan switch does not. On Home, their rows have a bell like the prayers, which turns
  the alert on or off.

### Changed
- Wake-up alarms keep the melody as their default sound, now named "Default melody". If the azan
  recording cannot be played, the melody plays instead of silence.
- Clearer names for the release files: `Salaat-Windows-x64-Installer.exe` (was `Salaat-Setup.exe`),
  `Salaat-Windows-x64-Portable.zip` (was `Salaat-windows-x64.zip`), `Salaat-Android.apk`,
  `Salaat-Linux-x64.tar.gz`, `Salaat-macOS.zip` and `Salaat-Checksums-SHA256.txt` (was `SHA256SUMS.txt`).
  An installed app still updates in place.
- The download page uses the Vazirmatn font, and its texts now list every system that has a version.
- The macOS app is still built for every release, but no longer on every push, and the iOS app is no
  longer built by GitHub Actions. The iOS project stays in the repository.
- Preparation for signing the Windows files through SignPath Foundation: a
  [code signing policy](CODE_SIGNING_POLICY.md), the installer now carries the product name `Salaat`
  and the full version, and the release workflow signs the program and the installer once the
  project is accepted (until then nothing changes and the files stay unsigned).

### Fixed
- A time that falls after 24:00 of its own day (Islamic midnight with the methods that count to
  sunrise, or Isha far north) was dropped from the schedule when the day changed, so an azan at such
  a time did not sound. It is kept now.
- Persian: the azan switch in the settings and the button on the home list read «اذان اذان مغرب»
  (and the same for Fajr and Dhuhr), because these prayer names already begin with «اذان». They now
  read «پخش صدا برای اذان مغرب» and «خاموش/روشن کردن صدای اذان مغرب».
- The browser version showed an empty Settings > App page. "Reset to defaults" is now there on every
  system, with a note that the browser keeps the settings only in that browser.

## [1.1.0] - 2026-11-13

### Added
- **Android app** (Android 7 and later), as an APK. The azan and the reminders are planned with
  Android ten days ahead, so they come even when the app is closed and after the phone restarts. The
  app asks for notifications when the first-run steps end; if Android does not allow exact alarm
  times (the azan could then come up to an hour late), a banner explains it and its Allow button opens
  the right system page.
- **Linux and macOS desktop apps** (`Salaat-linux-x64.tar.gz`, `Salaat-macos.zip`): window, tray icon,
  notifications and the azan while the app runs. Start-with-the-system and wake-up alarms remain
  Windows-only. The macOS app is not notarised yet (right-click > Open the first time).
- **Web version** at https://amin-mashayekhan.github.io/Salaat-Aviny-Prayer-Times/app/ for any system,
  iPhone included: settings stay in the browser; the azan sounds while the page is open. Backup files,
  sound files and the clock check are not available there.
- iOS project (built unsigned by CI); publishing it needs an Apple developer account.
- Every platform shows Salaat with its own icon.
- Phone layout: a navigation bar at the bottom on narrow screens. Options that do not exist on a phone
  (start with the system, start minimised, close to tray, the Wake-up screen) are hidden there.
  The first-run steps use the whole screen.

### Notes
- On a phone the azan notification plays the azan sound that comes with the app; the sound chosen in
  the settings is used for previews in the app. Set the loudness with the phone's notification volume.

## [1.0.1] - 2026-11-13

First public release (Windows 10 and 11, 64-bit). It contains every feature listed under 1.0.0 in
[CHANGELOG.md](https://github.com/Amin-Mashayekhan/Salaat-Aviny-Prayer-Times/blob/main/CHANGELOG.md),
plus these fixes found in a review before publishing:

### Fixed
- Qibla map: it went blank after switching between the street and satellite styles, or after turning
  the map off and on.
- Qibla map: two taps on the same spot stopped the map from following the next chosen source.
- Arabic and Urdu: city and province names are shown in Arabic script instead of Latin letters.
- Place search: the notice now also says that choosing a place sends its coordinates to Open-Meteo
  (for its time zone and height), where that happens.
- Settings: choosing a place that is already saved says so instead of "added".
- The About page and the diagnostics report show the real version.
- Installer: app icon and links to the project, its issue tracker and the download page.

## [1.0.0] - 2026-11-12

Tagged but not published; its draft release was replaced by 1.0.1.

### Prayer times and azan
- Imsak, Fajr, Sunrise, Dhuhr, Asr, Sunset, Maghrib, Isha and Islamic midnight with the Tehran
  (Institute of Geophysics) and Jafari (Leva, Qom) methods and five international methods.
- Azan sound and volume per prayer, reminders before the azan, quick mute, one-click stop, tray icon
  and notifications.
- No daylight-saving logic of its own: UTC offsets come from a bundled time-zone database or from a
  fixed offset chosen by the user, and the app never changes that choice.
- Wake-up alarms that can wake the PC from sleep.

### Dates
- Shamsi, Hijri (with manual adjustment) and Gregorian calendars, a date converter and a monthly
  timetable.

### Qibla
- Compass and the times the sun stands in the qibla direction.
- Map with a street style and a satellite style, the shortest path to the Kaaba, and three places to
  measure from: the chosen city, the device position (asked only on request) or any point, found by
  tapping the map, typing coordinates or searching a place by name.

### Choosing a place
- Offline list of Iranian cities, or search any city in the world online once; the app then keeps
  what it needs and works offline. The search box says what is sent where: the typed text to
  OpenStreetMap's search, and the coordinates of the chosen place to Open-Meteo for its time zone.
  Map pictures are never downloaded in bulk (16 MB cache at most).

### Command line
- `--minimized`, `--wake <id>` and `--page <home|timetable|calendar|qibla|wakeup|settings>` (open on a
  screen, for shortcuts).

### Languages
- Persian, English, Arabic, Turkish, Urdu, Azerbaijani, Indonesian and French, with right-to-left
  layout and matching digit styles. City names are shown in Arabic script for Persian, Arabic and
  Urdu. Translations other than Persian and English await a native speaker's review.

### About
- Developer information (name, GitHub, Telegram, e-mail, mobile with a note that calls and texts work only from Iran), the MIT licence, ways to support the project and how to contribute, with the countries each
  way of giving works from.
