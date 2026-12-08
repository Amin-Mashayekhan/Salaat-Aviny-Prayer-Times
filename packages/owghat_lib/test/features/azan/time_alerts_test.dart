import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:owghat_lib/src/core/platform/app_notifier.dart';
import 'package:owghat_lib/src/core/platform/notice_scheduler.dart';
import 'package:owghat_lib/src/features/azan/application/azan_playback.dart';
import 'package:owghat_lib/src/features/locations/data/location_repository.dart';
import 'package:owghat_lib/src/features/notifications/application/notification_actions.dart';
import 'package:owghat_lib/src/features/prayer_times/domain/prayer_day.dart';
import 'package:owghat_lib/src/features/scheduler/application/notice_planner.dart';
import 'package:owghat_lib/src/features/scheduler/application/scheduler_providers.dart';
import 'package:owghat_lib/src/features/scheduler/application/wake_alarm_hook.dart';
import 'package:owghat_lib/src/features/settings/domain/app_settings.dart';
import 'package:owghat_lib/src/features/settings/domain/sound_ref.dart';
import 'package:owghat_lib/src/features/tray/application/tray_providers.dart';
import 'package:owghat_lib/src/features/tray/domain/tray_ids.dart';
import 'package:prayer_core/prayer_core.dart';

import '../../support/platform_world.dart';
import '../../support/test_data.dart';

/// Settings with the alert of [time] switched on.
AppSettings _alertOn(
  Prayer time, {
  SoundRef sound = SoundRef.melody,
  double volume = 1,
  MuteSetting mute = MuteSetting.none,
  bool azanMaster = true,
  int reminder = 0,
}) => AppSettings(
  azan: AzanSettings(
    enabled: azanMaster,
    timeAlerts: {
      ...AzanSettings.defaultTimeAlerts,
      time: PrayerAzan(enabled: true, sound: sound, volume: volume),
    },
    mute: mute,
  ),
  reminders: ReminderSettings(
    alertMinutes: {...ReminderSettings.defaultAlertMinutes, time: reminder},
  ),
);

ScheduledEvent _alertEvent(
  Prayer time, {
  required int hour,
  required int minute,
}) => ScheduledEvent(
  kind: EventKind.timeAlert,
  instantUtc: PlatformWorld.tehran(hour, minute),
  date: CivilDate(2026, 11, 11),
  prayer: time,
);

final Provider<List<ScheduledEvent>> _schedule = Provider(buildScheduleEvents);
final Provider<List<PlannedNotice>> _plan = Provider(buildPlannedNotices);

/// The alerts of sunrise, sunset and Islamic midnight: what sounds, what is
/// shown, and when they are scheduled.
void main() {
  late LocationRepository repo;
  setUpAll(() async => repo = await loadTestRepository());

  Future<void> dispatch(
    PlatformWorld w,
    ScheduledEvent event,
    CatchUpDecision decision,
  ) => w.read(eventDispatcherProvider).dispatch(event, decision);

  PlatformWorld worldAt(
    int hour,
    int minute, {
    AppSettings? settings,
    List<Override> extra = const [],
  }) {
    final w = PlatformWorld(
      repo,
      settings: settings,
      now: PlatformWorld.tehran(hour, minute),
      extra: extra,
    );
    addTearDown(w.dispose);
    return w;
  }

  group('at the time', () {
    test('fire: the melody at its volume and a toast with Stop', () async {
      final w = worldAt(17, 5, settings: _alertOn(Prayer.sunset, volume: 0.5));
      await dispatch(
        w,
        _alertEvent(Prayer.sunset, hour: 17, minute: 5),
        CatchUpDecision.fire,
      );
      expect(w.audio.plays.single.sound, SoundRef.melody);
      // Master volume 0.6 times the volume of the alert.
      expect(w.audio.plays.single.volume, closeTo(0.3, 1e-9));
      final toast = w.notifier.shown.single;
      expect(toast.title, 'غروب آفتاب');
      expect(toast.body, 'تهران · ۱۷:۰۵');
      expect(toast.buttons.single.kind, NotificationActionKind.stop);
      final state = w.read(azanPlaybackProvider);
      expect(state.playing, isTrue);
      expect(state.prayer, Prayer.sunset);
    });

    test('fireLate: still sounds, and the toast shows the time', () async {
      final w = worldAt(17, 7, settings: _alertOn(Prayer.sunset));
      await dispatch(
        w,
        _alertEvent(Prayer.sunset, hour: 17, minute: 5),
        CatchUpDecision.fireLate,
      );
      expect(w.audio.plays, hasLength(1));
      expect(w.notifier.shown.single.body, 'تهران · ۱۷:۰۵');
    });

    for (final decision in [
      CatchUpDecision.drop,
      CatchUpDecision.notifyMissed,
      CatchUpDecision.notYetDue,
      CatchUpDecision.alreadyHandled,
    ]) {
      test('$decision: nothing at all', () async {
        final w = worldAt(20, 0, settings: _alertOn(Prayer.sunset));
        await dispatch(
          w,
          _alertEvent(Prayer.sunset, hour: 17, minute: 5),
          decision,
        );
        expect(w.audio.plays, isEmpty);
        expect(w.notifier.shown, isEmpty);
      });
    }

    test('an alert that is off: silent and no toast', () async {
      final w = worldAt(17, 5);
      await dispatch(
        w,
        _alertEvent(Prayer.sunset, hour: 17, minute: 5),
        CatchUpDecision.fire,
      );
      expect(w.audio.plays, isEmpty);
      expect(w.notifier.shown, isEmpty);
    });

    test('the master switch of the azan does not silence an alert', () async {
      final w = worldAt(
        6,
        40,
        settings: _alertOn(Prayer.sunrise, azanMaster: false),
      );
      await dispatch(
        w,
        _alertEvent(Prayer.sunrise, hour: 6, minute: 40),
        CatchUpDecision.fire,
      );
      expect(w.audio.plays.single.sound, SoundRef.melody);
      expect(w.notifier.shown.single.title, 'طلوع آفتاب');
    });

    test('muted: a toast without Stop, no sound', () async {
      final w = worldAt(
        17,
        5,
        settings: _alertOn(
          Prayer.sunset,
          mute: MuteSetting(until: PlatformWorld.tehran(18, 0)),
        ),
      );
      await dispatch(
        w,
        _alertEvent(Prayer.sunset, hour: 17, minute: 5),
        CatchUpDecision.fire,
      );
      expect(w.audio.plays, isEmpty);
      final toast = w.notifier.shown.single;
      expect(toast.title, 'غروب آفتاب');
      expect(toast.buttons, isEmpty);
    });

    test('never cuts an azan that is sounding: only the toast', () async {
      // Where Maghrib is at sunset, both are due in the same minute.
      final w = worldAt(17, 5, settings: _alertOn(Prayer.sunset));
      await dispatch(
        w,
        w.azanEvent(Prayer.maghrib, hour: 17, minute: 5),
        CatchUpDecision.fire,
      );
      await dispatch(
        w,
        _alertEvent(Prayer.sunset, hour: 17, minute: 5),
        CatchUpDecision.fire,
      );
      expect(w.audio.plays.single.sound, SoundRef.defaultAzan);
      expect(w.read(azanPlaybackProvider).prayer, Prayer.maghrib);
      expect(w.notifier.shown.map((t) => t.title), ['اذان مغرب', 'غروب آفتاب']);
      expect(w.notifier.shown.last.buttons, isEmpty);
    });

    test(
      'never cuts a wake-up alarm that is ringing: only the toast',
      () async {
        final w = worldAt(
          6,
          40,
          settings: _alertOn(Prayer.sunrise),
          extra: [wakeAlarmRingingProvider.overrideWithValue(true)],
        );
        await dispatch(
          w,
          _alertEvent(Prayer.sunrise, hour: 6, minute: 40),
          CatchUpDecision.fire,
        );
        expect(w.audio.plays, isEmpty);
        expect(w.notifier.shown.single.title, 'طلوع آفتاب');
        expect(w.notifier.shown.single.buttons, isEmpty);
      },
    );

    test('an azan replaces an alert that is sounding', () async {
      final w = worldAt(17, 5, settings: _alertOn(Prayer.sunset));
      await dispatch(
        w,
        _alertEvent(Prayer.sunset, hour: 17, minute: 5),
        CatchUpDecision.fire,
      );
      await dispatch(
        w,
        w.azanEvent(Prayer.maghrib, hour: 17, minute: 5),
        CatchUpDecision.fire,
      );
      expect(w.audio.plays.map((p) => p.sound), [
        SoundRef.melody,
        SoundRef.defaultAzan,
      ]);
      expect(w.read(azanPlaybackProvider).prayer, Prayer.maghrib);
    });

    test('a missing file: the melody plays, never the azan, and a notice '
        'says so', () async {
      const missing = SoundRef.file('/missing/birds.mp3');
      final w = worldAt(
        17,
        5,
        settings: _alertOn(Prayer.sunset, sound: missing),
      );
      w.audio.failing.add(missing);
      await dispatch(
        w,
        _alertEvent(Prayer.sunset, hour: 17, minute: 5),
        CatchUpDecision.fire,
      );
      expect(w.audio.plays.map((p) => p.sound), [missing, SoundRef.melody]);
      expect(w.notifier.shown.map((t) => t.body), [
        'تهران · ۱۷:۰۵',
        'فایل صدای هشدار پیدا نشد؛ صدای پیش‌فرض پخش شد.',
      ]);
      expect(w.notifier.shown.first.buttons, hasLength(1));
    });

    test('nothing can be played: the toast has no Stop and a notice says '
        'so', () async {
      final w = worldAt(17, 5, settings: _alertOn(Prayer.sunset));
      w.audio.failing.add(SoundRef.melody);
      await dispatch(
        w,
        _alertEvent(Prayer.sunset, hour: 17, minute: 5),
        CatchUpDecision.fire,
      );
      expect(w.notifier.shown.first.buttons, isEmpty);
      expect(w.notifier.shown.last.body, 'پخش صدای هشدار ممکن نشد.');
      expect(w.read(azanPlaybackProvider).playing, isFalse);
    });
  });

  group('stop buttons', () {
    test('the Stop of an alert toast stops the alert', () async {
      final w = worldAt(17, 5, settings: _alertOn(Prayer.sunset));
      w.read(notificationActionRouterProvider);
      await w.read(azanPlaybackProvider.notifier).playTimeAlert(Prayer.sunset);
      w.notifier.press(NotificationActionKind.stop, tag: 'time-alert');
      await Future<void>.delayed(Duration.zero);
      expect(w.read(azanPlaybackProvider).playing, isFalse);
    });

    test('the Stop of an alert toast leaves an azan that took over alone, '
        'and the Stop of the azan toast stops it', () async {
      final w = worldAt(17, 5, settings: _alertOn(Prayer.sunset));
      w.read(notificationActionRouterProvider);
      final playback = w.read(azanPlaybackProvider.notifier);
      await playback.playTimeAlert(Prayer.sunset);
      await playback.playAzan(Prayer.maghrib);
      w.notifier.press(NotificationActionKind.stop, tag: 'time-alert');
      await Future<void>.delayed(Duration.zero);
      expect(w.read(azanPlaybackProvider).prayer, Prayer.maghrib);
      w.notifier.press(NotificationActionKind.stop, tag: 'azan');
      await Future<void>.delayed(Duration.zero);
      expect(w.read(azanPlaybackProvider).playing, isFalse);
    });

    test('the tray says "Stop alert" while an alert plays and "Stop azan" '
        'while an azan plays', () async {
      final w = worldAt(17, 5, settings: _alertOn(Prayer.sunset));
      final playback = w.read(azanPlaybackProvider.notifier);
      await playback.playTimeAlert(Prayer.sunset);
      expect(w.read(trayMenuProvider).find(TrayIds.stop)!.label, 'توقف هشدار');
      await playback.playAzan(Prayer.maghrib);
      expect(w.read(trayMenuProvider).find(TrayIds.stop)!.label, 'توقف اذان');
    });
  });

  group('reminder before the time', () {
    test('a quiet toast with the lead time, and the chime', () async {
      final w = worldAt(
        6,
        30,
        settings: _alertOn(Prayer.sunrise, reminder: 10),
      );
      await dispatch(
        w,
        w.reminderEvent(Prayer.sunrise, hour: 6, minute: 40),
        CatchUpDecision.fire,
      );
      final toast = w.notifier.shown.single;
      expect(toast.title, '۱۰ دقیقه تا طلوع آفتاب');
      expect(toast.silent, isTrue);
      expect(w.audio.plays.single.sound, SoundRef.chime);
    });
  });

  group('playback', () {
    test('the alert of a time plays its own sound at its own volume', () async {
      const birds = SoundRef.file('/sounds/birds.mp3');
      final w = worldAt(
        6,
        40,
        settings: _alertOn(Prayer.sunrise, sound: birds, volume: 0.25),
      );
      final result = await w
          .read(azanPlaybackProvider.notifier)
          .playTimeAlert(Prayer.sunrise);
      expect(result, AzanPlayResult.played);
      expect(w.audio.plays.single.sound, birds);
      expect(w.audio.plays.single.volume, closeTo(0.6 * 0.25, 1e-9));
    });

    test('a preview of an alert sound falls back to the melody; the preview '
        'of an azan still falls back to the azan', () async {
      const missing = SoundRef.file('/missing/x.mp3');
      final w = worldAt(6, 40);
      w.audio.failing.add(missing);
      final controller = w.read(azanPlaybackProvider.notifier);
      expect(
        await controller.preview(missing, azanFallback: false),
        AzanPlayResult.playedFallback,
      );
      expect(w.audio.plays.last.sound, SoundRef.melody);
      expect(await controller.preview(missing), AzanPlayResult.playedFallback);
      expect(w.audio.plays.last.sound, SoundRef.defaultAzan);
    });
  });

  group('schedule', () {
    test('nothing is scheduled for these times while every alert is off', () {
      final w = worldAt(12, 0);
      final kinds = w.read(_schedule).map((e) => e.kind).toSet();
      expect(kinds, isNot(contains(EventKind.timeAlert)));
      expect(
        w.read(_schedule).where((e) => e.prayer?.hasAlert ?? false),
        isEmpty,
      );
    });

    test('an alert and its reminder are scheduled like an azan', () {
      final w = worldAt(12, 0, settings: _alertOn(Prayer.sunset, reminder: 15));
      final events = w.read(_schedule);
      final alert = events.firstWhere(
        (e) => e.id == 'timeAlert:sunset:2026-11-11',
      );
      final reminder = events.firstWhere(
        (e) => e.id == 'reminder:sunset:2026-11-11',
      );
      expect(
        alert.instantUtc.difference(reminder.instantUtc),
        const Duration(minutes: 15),
      );
      expect(reminder.relatedInstantUtc, alert.instantUtc);
      // The other two times stay unscheduled.
      expect(
        events.where((e) => e.kind == EventKind.timeAlert).map((e) => e.prayer),
        everyElement(Prayer.sunset),
      );
    });

    test('Islamic midnight after 24:00 is still scheduled after the day '
        'has changed', () {
      // Tehran with the Muslim World League method, 22 June, one minute past
      // twelve at night: the Islamic midnight of 21 June (midway from sunset
      // to sunrise, six minutes past twelve) is still to come.
      final now = DateTime.utc(2026, 6, 21, 20, 31);
      final w = PlatformWorld(
        repo,
        settings: _alertOn(Prayer.midnight).copyWith(
          calculation: CalculationSettings(
            params: CalculationMethod.mwl.params,
          ),
        ),
        now: now,
      );
      addTearDown(w.dispose);
      final events = w.read(_schedule);
      final carried = events.where((e) => e.date == CivilDate(2026, 6, 21));
      expect(carried.map((e) => e.id), ['timeAlert:midnight:2026-06-21']);
      expect(carried.single.instantUtc.isAfter(now), isTrue);
      expect(
        carried.single.instantUtc.difference(now),
        lessThan(const Duration(minutes: 10)),
      );
      expect(
        events.map((e) => e.id),
        contains('timeAlert:midnight:2026-06-22'),
      );
    });

    test('only the times that run past 24:00 are carried into the next '
        'day', () {
      PrayerDay at(Map<Prayer, Duration> times) {
        final date = CivilDate(2026, 6, 21);
        const offset = Duration(hours: 3, minutes: 30);
        final start = date.asUtcMidnight.subtract(offset);
        return PrayerDay(
          date: date,
          utcOffset: offset,
          times: PrayerTimes(times),
          instants: {for (final e in times.entries) e.key: start.add(e.value)},
        );
      }

      final dayBefore = at({
        Prayer.isha: const Duration(hours: 21, minutes: 50),
        Prayer.midnight: const Duration(hours: 24, minutes: 13),
      });
      final first = PrayerDay(
        date: CivilDate(2026, 6, 22),
        utcOffset: const Duration(hours: 3, minutes: 30),
        times: PrayerTimes(const {}),
        instants: const {},
      );
      expect(instantsCarriedInto(first, dayBefore: dayBefore).keys, [
        Prayer.midnight,
      ]);
    });
  });

  group('on a phone', () {
    test('the alert and its reminder are planned as notifications, the '
        'alert with its own sound', () {
      final w = worldAt(12, 0, settings: _alertOn(Prayer.sunset, reminder: 15));
      final notices = w.read(_plan);
      final alerts = notices.where(
        (n) => n.kind == PlannedNoticeKind.timeAlert,
      );
      expect(alerts, hasLength(plannedNoticeDays));
      expect(alerts.every((n) => n.sound), isTrue);
      expect(alerts.first.spec.title, 'غروب آفتاب');
      expect(alerts.first.spec.buttons, isEmpty);
      expect(
        notices.where(
          (n) =>
              n.kind == PlannedNoticeKind.reminder &&
              n.spec.title.contains('غروب آفتاب'),
        ),
        hasLength(plannedNoticeDays),
      );
    });

    test('while the azan is muted the alert is planned silent', () {
      final w = worldAt(
        12,
        0,
        settings: _alertOn(
          Prayer.sunset,
          mute: const MuteSetting(indefinite: true),
        ),
      );
      final alerts = w
          .read(_plan)
          .where((n) => n.kind == PlannedNoticeKind.timeAlert);
      expect(alerts, isNotEmpty);
      expect(alerts.every((n) => !n.sound), isTrue);
    });

    test('where Maghrib is at sunset the alert is planned silent and the '
        'azan keeps its sound', () {
      // The Muslim World League method puts Maghrib at sunset.
      final w = worldAt(
        12,
        0,
        settings: _alertOn(Prayer.sunset).copyWith(
          calculation: CalculationSettings(
            params: CalculationMethod.mwl.params,
          ),
        ),
      );
      final notices = w.read(_plan);
      final alerts = notices
          .where((n) => n.kind == PlannedNoticeKind.timeAlert)
          .toList();
      final maghribs = notices
          .where(
            (n) =>
                n.kind == PlannedNoticeKind.azan &&
                n.spec.title.contains('مغرب'),
          )
          .toList();
      expect(alerts, hasLength(plannedNoticeDays));
      expect(
        alerts.map((n) => n.instantUtc),
        maghribs.map((n) => n.instantUtc),
      );
      expect(alerts.every((n) => !n.sound), isTrue);
      expect(maghribs.every((n) => n.sound), isTrue);
    });

    test('with the Maghrib azan off the alert at sunset keeps its sound', () {
      final base = _alertOn(Prayer.sunset);
      final w = worldAt(
        12,
        0,
        settings: base.copyWith(
          calculation: CalculationSettings(
            params: CalculationMethod.mwl.params,
          ),
          azan: base.azan.copyWith(
            perPrayer: {
              ...AzanSettings.defaultPerPrayer,
              Prayer.maghrib: const PrayerAzan(),
            },
          ),
        ),
      );
      final alerts = w
          .read(_plan)
          .where((n) => n.kind == PlannedNoticeKind.timeAlert);
      expect(alerts, isNotEmpty);
      expect(alerts.every((n) => n.sound), isTrue);
    });

    test('no alert is planned while every alert is off', () {
      final w = worldAt(12, 0);
      expect(
        w.read(_plan).where((n) => n.kind == PlannedNoticeKind.timeAlert),
        isEmpty,
      );
    });
  });
}
