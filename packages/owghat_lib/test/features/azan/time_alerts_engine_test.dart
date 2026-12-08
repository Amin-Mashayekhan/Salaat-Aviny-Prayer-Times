import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:owghat_lib/src/core/platform/audio_output.dart';
import 'package:owghat_lib/src/core/platform/fakes/fake_notice_scheduler.dart';
import 'package:owghat_lib/src/core/platform/notice_scheduler.dart';
import 'package:owghat_lib/src/core/platform/platform_capabilities.dart';
import 'package:owghat_lib/src/core/platform/platform_providers.dart';
import 'package:owghat_lib/src/features/azan/application/azan_playback.dart';
import 'package:owghat_lib/src/features/locations/data/location_repository.dart';
import 'package:owghat_lib/src/features/scheduler/application/notice_planner.dart';
import 'package:owghat_lib/src/features/settings/domain/app_settings.dart';
import 'package:owghat_lib/src/features/settings/domain/sound_ref.dart';
import 'package:prayer_core/prayer_core.dart';

import '../../support/platform_world.dart';
import '../../support/sim_world.dart';
import '../../support/test_data.dart';

/// Islamic midnight of 2026-06-21 in Tehran with the MWL method (midway from
/// sunset to sunrise): 24:06 local, i.e. 00:06 on 22 June.
final DateTime _midnightUtc = DateTime.utc(2026, 6, 21, 20, 36);
const String _midnightId = 'timeAlert:midnight:2026-06-21';

/// MWL counts midnight from sunset to sunrise, so it falls after 24:00.
AppSettings _midnightAlertMwl() {
  final alerts = {...AzanSettings.defaultTimeAlerts};
  alerts[Prayer.midnight] = const PrayerAzan(enabled: true);
  final minutes = {...ReminderSettings.defaultAlertMinutes};
  minutes[Prayer.midnight] = 0;
  return AppSettings(
    calculation: CalculationSettings(params: CalculationMethod.mwl.params),
    azan: AzanSettings(timeAlerts: alerts),
    reminders: ReminderSettings(alertMinutes: minutes),
  );
}

/// Local Tehran time (UTC+03:30) on [day] of June 2026 as a UTC instant.
DateTime _tehranJune(int day, int hour, int minute) => DateTime.utc(
  2026,
  6,
  day,
  hour,
  minute,
).subtract(const Duration(hours: 3, minutes: 30));

void main() {
  late LocationRepository repo;
  setUpAll(() async => repo = await loadTestRepository());

  /// Runs the real schedule engine with the wall clock starting at [start].
  void inJune(
    String name,
    DateTime start,
    void Function(SimWorld w, void Function(DateTime to) advanceTo) body,
  ) {
    test(name, () {
      fakeAsync((async) {
        final w = SimWorld(async, repo, settings: _midnightAlertMwl());
        addTearDown(w.dispose);
        // Start the world at [start] instead of its default November day.
        w.jump = start.difference(w.base);
        w.start();
        void advanceTo(DateTime to) {
          async
            ..elapse(to.difference(w.wall()))
            ..flushMicrotasks();
        }

        body(w, advanceTo);
      });
    });
  }

  List<Dispatched> midnightAlerts(SimWorld w) => [
    for (final c in w.dispatcher.calls)
      if (c.id == _midnightId) c,
  ];

  group('a midnight that falls after 24:00 (engine)', () {
    inJune(
      'is dispatched once, at its time, across the day change',
      _tehranJune(21, 21, 0),
      (w, advanceTo) {
        advanceTo(_tehranJune(21, 23, 59));
        expect(midnightAlerts(w), isEmpty);
        // Past the local day change: the schedule is rebuilt in between.
        advanceTo(_tehranJune(22, 0, 3));
        expect(midnightAlerts(w), isEmpty);
        advanceTo(_tehranJune(22, 0, 7));
        final alerts = midnightAlerts(w);
        expect(alerts, hasLength(1));
        expect(alerts.single.decision, CatchUpDecision.fire);
        expect(
          alerts.single.at.difference(_midnightUtc).inSeconds.abs(),
          lessThanOrEqualTo(1),
        );
      },
    );

    inJune(
      'is not dispatched again when the next night comes',
      _tehranJune(21, 21, 0),
      (w, advanceTo) {
        advanceTo(_tehranJune(22, 1, 0));
        expect(midnightAlerts(w), hasLength(1));
        advanceTo(_tehranJune(23, 1, 0));
        expect(midnightAlerts(w), hasLength(1));
        // The following night has its own alert, once.
        expect(
          w.dispatcher.calls
              .where((c) => c.id == 'timeAlert:midnight:2026-06-22')
              .length,
          1,
        );
      },
    );

    inJune(
      'a cold start before it still fires the carried alert once',
      _tehranJune(22, 0, 1),
      (w, advanceTo) {
        expect(midnightAlerts(w), isEmpty);
        advanceTo(_tehranJune(22, 0, 7));
        expect(midnightAlerts(w), hasLength(1));
        advanceTo(_tehranJune(22, 3, 0));
        expect(midnightAlerts(w), hasLength(1));
      },
    );
  });

  group('a midnight that falls after 24:00 (phone planner)', () {
    test('the carried alert is planned at its instant with its local time', () {
      final scheduler = FakeNoticeScheduler();
      final w = PlatformWorld(
        repo,
        settings: _midnightAlertMwl(),
        now: _tehranJune(22, 0, 1),
        extra: [
          platformCapabilitiesProvider.overrideWithValue(
            PlatformCapabilities.mobile,
          ),
          noticeSchedulerProvider.overrideWithValue(scheduler),
        ],
      );
      addTearDown(w.dispose);
      final notices = w.read(Provider(buildPlannedNotices));
      final carried = notices.where(
        (n) =>
            n.kind == PlannedNoticeKind.timeAlert &&
            n.instantUtc == _midnightUtc,
      );
      expect(carried, hasLength(1));
      // 00:06 local, in Persian digits like every other text.
      expect(carried.single.spec.body, contains('۰۰:۰۶'));
    });
  });

  group('asynchronous failure while an alert sounds', () {
    const gone = SoundRef.file('C:/gone/alert.mp3');

    AppSettings alertWith(SoundRef sound) => AppSettings(
      azan: AzanSettings(
        timeAlerts: {
          ...AzanSettings.defaultTimeAlerts,
          Prayer.sunset: PrayerAzan(enabled: true, sound: sound),
        },
      ),
    );

    Future<PlatformWorld> sounding(SoundRef sound) async {
      final w = PlatformWorld(repo, settings: alertWith(sound));
      addTearDown(w.dispose);
      await w.read(azanPlaybackProvider.notifier).playTimeAlert(Prayer.sunset);
      return w;
    }

    test(
      'a file that fails later falls back to the melody, not the azan',
      () async {
        final w = await sounding(gone);
        w.audio.failPlayback();
        await settle();
        expect(w.audio.plays.map((p) => p.sound), [gone, SoundRef.melody]);
        expect(w.read(azanPlaybackProvider).playing, isTrue);
        expect(w.read(azanPlaybackProvider).prayer, Prayer.sunset);
      },
    );

    test('a melody that fails later ends the playback', () async {
      final w = await sounding(SoundRef.melody);
      w.audio.failPlayback();
      await settle();
      expect(w.audio.plays.map((p) => p.sound), [SoundRef.melody]);
      expect(w.read(azanPlaybackProvider), const AzanPlaybackState());
    });

    test(
      'file, then melody failing: playback ends and no azan plays',
      () async {
        final w = await sounding(gone);
        w.audio.failPlayback();
        await settle();
        w.audio.failPlayback();
        await settle();
        expect(w.audio.plays.map((p) => p.sound), [gone, SoundRef.melody]);
        expect(
          w.audio.plays.any((p) => p.sound == SoundRef.defaultAzan),
          isFalse,
        );
        expect(w.read(azanPlaybackProvider), const AzanPlaybackState());
      },
    );

    test(
      'a failure reported as a state event is handled the same way',
      () async {
        final w = await sounding(gone);
        w.audio.emit(const AudioPlaybackState(status: AudioStatus.failed));
        await settle();
        expect(w.audio.plays.last.sound, SoundRef.melody);
      },
    );
  });
}
