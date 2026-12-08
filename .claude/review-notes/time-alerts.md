# Review guide: alerts for sunrise, sunset and Islamic midnight

Working notes for the next review pass. Not part of the project: delete this file after the review.
Written 2026-12-08. Nothing here is committed; the working tree also holds earlier, unrelated
uncommitted work (release file names, download site, the azan recording as default, first-run "choose
your own azan" button, SignPath preparation). Review only what is listed here.

## The request

The user (in Persian): sunrise, sunset and Islamic midnight should have a reminder, a sound, an on/off
switch and settings, like the azan.

## What was built

| Behaviour | Where |
|---|---|
| `Prayer.hasAlert` (sunrise, sunset, midnight); never overlaps `hasAzan` | `packages/prayer_core/lib/src/calculation/prayer.dart` |
| `EventKind.timeAlert`; builder takes `alertEnabled`; reminders for alerts by the same rule as azans | `prayer_core/lib/src/schedule/scheduled_event.dart`, `schedule_builder.dart` |
| Catch-up: on time `fire`, up to 3 min late `fireLate`, later `drop` (no "missed" notice); not part of the "only the latest azan plays" rule | `prayer_core/lib/src/schedule/catch_up_policy.dart` |
| Settings: `AzanSettings.timeAlerts` (reuses `PrayerAzan`: enabled, sound, volume), default off with the melody; `alertOf`, `enabledAlerts` (ignores the azan master switch). `ReminderSettings.alertMinutes`, `minutesFor`, `allMinutes`; stored in the same `reminders.perPrayer` JSON map as the prayers | `owghat_lib/.../settings/domain/app_settings.dart` |
| Controller: `setTimeAlert`; `setReminderMinutes` accepts the three times | `.../settings/application/settings_controller.dart`, `settings_actions.dart` |
| Playback: `playTimeAlert`; a failing alert sound falls back to the melody, never the azan (`_azanFallback`); `preview(azanFallback:)` | `.../azan/application/azan_playback.dart` |
| Dispatcher `_timeAlert`: sound + toast with Stop; silent (toast only) while muted, while an azan sounds, or while a wake-up alarm rings | `.../scheduler/application/app_schedule_dispatcher.dart`, `wake_alarm_hook.dart` (`wakeAlarmRingingProvider`), `app/bootstrap.dart` (override) |
| Times of yesterday after 24:00 are carried into today's schedule (`instantsCarriedInto`). This also fixes a pre-existing loss of such azans at the day change | `.../prayer_times/domain/prayer_day.dart`, `scheduler_providers.dart`, `notice_planner.dart` |
| Phones: `PlannedNoticeKind.timeAlert`; channels `time_alert` / `time_alert_silent` with raw `melody`; an alert in the same minute as a sounding azan is planned silent | `notice_planner.dart`, `core/platform/notice_scheduler.dart`, `app/lib/src/platform/mobile/mobile_notifications.dart`, `app/android/app/src/main/res/raw/melody.wav` + `keep.xml` |
| UI: three alert cards after the prayer cards on the Azan page (same widget as a prayer); a second group on the Reminders page | `.../settings/presentation/azan_section.dart`, `reminders_section.dart` |
| Side places: tray "Stop alert", Stop of an alert toast leaves an azan alone, home reminder summary counts alerts that are on, diagnostics labels, wake-alarm editor preview falls back to the melody | `tray_menu_builder.dart`, `tray_providers.dart`, `notification_actions.dart`, `home_status.dart`, `status_card.dart`, `diagnostics_*`, `alarm_editor_dialog.dart` |
| Texts: 10 new keys in all eight ARB files (`settingsAlertsTitle`, `settingsAlertsHelp`, `settingsAlertSwitch`, `settingsAlertVolume`, `notifAlertSoundFallback`, `notifAlertFailed`, `diagEventAlert`, `settingsRemSummaryAlert`, `settingsRemAlertNote`, `trayMenuStopAlert`) | `packages/owghat_lib/lib/l10n/` |
| Docs | `CHANGELOG.md` (Added + Fixed), `PROGRESS.md`, `docs/product.md`, `docs/prayer-times.md`, `docs/manual-test-checklist.md` row 3.7 |

## Decisions worth challenging

1. **Alerts reuse `PrayerAzan`** rather than a new class: same three fields. A reviewer may prefer a
   named type; it would change the JSON only if the field names changed.
2. **The azan master switch does not affect alerts.** Its label says "Play the azan"; the alerts have
   their own switches. Mute and master volume do apply. The help text on the Azan page says so.
3. **Reminder minutes of the alerts share the JSON map `reminders.perPrayer`** with the prayers. An
   older app reads only the five prayer names and ignores the rest, so a downgrade is safe to read.
4. **An alert never cuts an azan; an azan does replace an alert.** Methods without a Maghrib angle (MWL
   and the other Sunni methods) put Maghrib at sunset, so both fall in the same minute.
5. **Default sound of an alert is the melody**, not the azan recording, so an alert never sounds like
   an azan.

## Review findings already handled (from an independent review pass)

- Phone: alert and azan in the same minute → alert planned silent. Test in `time_alerts_test.dart`
  ("where Maghrib is at sunset ...").
- Alert over a ringing wake-up alarm → toast only. Test "never cuts a wake-up alarm that is ringing".
  Only the provider override is tested; the bootstrap wiring
  (`wakeAlarmRingingProvider` ← `wakeAlarmControllerProvider.ringingAlarmId`) has no test.
- Wake-alarm editor preview fell back to the azan → now the melody. Test in `wake_page_test.dart`.
- Home reminder summary ignored alert reminders → counts those of alerts that are on.
  Test in `home_logic_test.dart`.
- Tray said "Stop azan" during an alert; an alert toast's Stop could stop the azan that replaced it →
  both fixed, tests in `time_alerts_test.dart` ("stop buttons").
- iOS keeps 63 notices → about four days with everything on; documented in `PROGRESS.md`, not changed.

## Not handled, known

- `AzanPlaybackController._onAudio` handles `AudioStatus.failed` without the `_confirmed` guard that
  `completed` has, so a late failure report from a replaced sound counts against the new one. Older
  than this feature; not changed.
- A wake-up alarm and an azan at the same minute still collide on the one audio output (older than
  this feature).
- Not heard in the running app; Android channels and a phone never tried; the Windows build in this
  checkout fails on a stale CMake cache that points to the folder's old path (`app/build/windows`).

## Added later the same day (release hardening)

- `.github/workflows/release.yml`, `check` job: fails when `CHANGELOG.md` has no `## [X.Y.Z]` section
  for the tag (the draft notes would otherwise say only "Salaat X.Y.Z"), and runs `flutter analyze`
  before the tests. The awk test was tried against v1.1.0 (passes), v1.0.1 (passes), v1.2.0 and v1.1
  (fail).
- Persian only: `settingsAzanPrayerSwitch`, `homeAzanToggleOn`, `homeAzanToggleOff` doubled «اذان»
  for Fajr, Dhuhr and Maghrib, whose Persian names already begin with it (older than the alerts).
  Now «پخش صدا برای {prayer}» and «خاموش/روشن کردن صدای {prayer}». Other languages unchanged.
- Web build run end to end: midnight reminder (chime) and alert (melody) fired on the second. The
  first try at sunset did not fire: see the new "Handled events are remembered by kind, prayer and
  date" note in `PROGRESS.md` (older than the alerts, not changed).
- Windows release build passes after moving the stale `app/build/windows` aside
  (`app/build/windows.stale-old-path`, safe to delete).

## Added after the user's look at the web build

- Home list (`prayer_times/presentation/today_list.dart`): sunrise, sunset and Islamic midnight get
  the same bell as the prayers; it calls `setTimeAlert` and keeps the alert's sound and volume. New
  texts `homeAlertToggleOn/Off`. Imsak still has no bell. Test: `home_page_test.dart` ("the bell of
  sunrise, sunset and Islamic midnight toggles its alert").
- Settings > App (`settings/presentation/app_section.dart`) was empty in the browser: every group
  depended on a capability the browser lacks, and "reset" sat inside the file-access group. Reset is
  now its own group on every platform; the browser adds `settingsAppBrowserNote`. Tests in
  `mobile_platform_test.dart` (browser, phone) and `settings_app_test.dart` (desktop).

## Tests

- `packages/prayer_core/test/schedule/schedule_test.dart`, `test/calculation/types_test.dart`
- `packages/owghat_lib/test/features/azan/time_alerts_test.dart` (dispatcher, playback, schedule,
  phone plan, stop buttons, tray)
- `packages/owghat_lib/test/features/azan/time_alerts_engine_test.dart` (real engine across the day
  change with MWL, where Tehran's midnight in June is 24:06; cold start; phone plan of the carried
  alert; asynchronous sound failures) — written by a helper agent, read but not line-by-line reviewed
- `settings_models_test.dart`, `settings_controller_test.dart`, `settings_sections_test.dart`,
  `home_logic_test.dart`, `wake_page_test.dart`

## How to check

```
export PATH="/e/Ermile/tools/flutter/bin:$PATH"
dart format --output=none --set-exit-if-changed packages app/lib tools   # `.` trips on app/build
flutter analyze                                                          # root, ~2 min
(cd packages/prayer_core && dart test)
(cd packages/owghat_lib && flutter test)                                 # ~11 min
```

Then manual-test-checklist row 3.7 in the real app.
