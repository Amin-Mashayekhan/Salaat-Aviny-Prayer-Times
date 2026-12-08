import 'package:flutter/material.dart' hide HourFormat;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:owghat_lib/src/core/platform/fakes/fake_audio_output.dart';
import 'package:owghat_lib/src/core/platform/fakes/fake_place_search.dart';
import 'package:owghat_lib/src/core/platform/fakes/fake_simple_services.dart';
import 'package:owghat_lib/src/core/platform/place_search.dart';
import 'package:owghat_lib/src/core/platform/platform_capabilities.dart';
import 'package:owghat_lib/src/core/platform/platform_providers.dart';
import 'package:owghat_lib/src/features/azan/application/azan_playback.dart';
import 'package:owghat_lib/src/features/locations/data/location_repository.dart';
import 'package:owghat_lib/src/features/locations/domain/saved_location.dart';
import 'package:owghat_lib/src/features/onboarding/application/onboarding_providers.dart';
import 'package:owghat_lib/src/features/settings/domain/app_settings.dart';
import 'package:owghat_lib/src/features/settings/domain/sound_ref.dart';

import '../../support/app_harness.dart';
import '../../support/test_data.dart';

// 20 Aban 1405, 15:30 in Tehran.
final _now = DateTime.utc(2026, 11, 11, 12);

void main() {
  late LocationRepository repo;

  setUpAll(() async {
    repo = await loadTestRepository();
  });

  Future<AppHarness> open(
    WidgetTester tester, {
    AppSettings? settings,
    Size size = const Size(1200, 800),
    double textScale = 1,
    Brightness brightness = Brightness.light,
    List<Override> overrides = const [],
  }) => AppHarness.pump(
    tester,
    repository: repo,
    now: _now,
    settings: settings,
    size: size,
    textScale: textScale,
    brightness: brightness,
    overrides: overrides,
    onboardingDone: false,
  );

  String text(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key))).data!;

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  group('flow', () {
    testWidgets('is shown instead of the shell and starts at step 1', (
      tester,
    ) async {
      final harness = await open(tester);
      expect(find.byKey(const Key('onboarding-card')), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(text(tester, 'onboarding-progress-text'), 'مرحله ۱ از ۳');
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byKey(const Key('onboarding-progress')),
            )
            .value,
        closeTo(1 / 3, 1e-9),
      );
      expect(find.byKey(const Key('onboarding-language-fa')), findsOneWidget);
      // Showing the flow changes no setting.
      expect(
        harness.current,
        const AppSettings.defaults().copyWith(onboardingCompleted: false),
      );
    });

    testWidgets('three steps, then Home with the countdown running', (
      tester,
    ) async {
      final harness = await open(tester);
      await tapKey(tester, 'onboarding-next');
      expect(text(tester, 'onboarding-progress-text'), 'مرحله ۲ از ۳');
      expect(find.byKey(const Key('onboarding-search')), findsOneWidget);
      expect(find.byKey(const Key('onboarding-back')), findsOneWidget);

      await tapKey(tester, 'onboarding-next');
      expect(text(tester, 'onboarding-progress-text'), 'مرحله ۳ از ۳');
      expect(find.byKey(const Key('onboarding-preview')), findsOneWidget);
      expect(find.text('شروع'), findsOneWidget);
      expect(harness.current.onboardingCompleted, isFalse);

      await tapKey(tester, 'onboarding-next');
      expect(harness.current.onboardingCompleted, isTrue);
      expect(find.byKey(const Key('onboarding-card')), findsNothing);
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byKey(const Key('hero-countdown')), findsOneWidget);
      expect(text(tester, 'hero-countdown'), '۰۱:۳۰:۰۰');
    });

    testWidgets('back returns to the previous step', (tester) async {
      await open(tester);
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-back');
      expect(text(tester, 'onboarding-progress-text'), 'مرحله ۱ از ۳');
      expect(find.byKey(const Key('onboarding-back')), findsNothing);
    });

    testWidgets('skip finishes at once and keeps every default', (
      tester,
    ) async {
      final harness = await open(tester);
      await tapKey(tester, 'onboarding-skip');
      expect(
        harness.current,
        const AppSettings.defaults().copyWith(onboardingCompleted: true),
      );
      expect(find.byKey(const Key('hero-countdown')), findsOneWidget);
    });

    testWidgets('skip is available on every step', (tester) async {
      await open(tester);
      await tapKey(tester, 'onboarding-next');
      expect(find.byKey(const Key('onboarding-skip')), findsOneWidget);
      await tapKey(tester, 'onboarding-next');
      expect(find.byKey(const Key('onboarding-skip')), findsOneWidget);
    });
  });

  group('language step', () {
    testWidgets('English switches the UI and the digits at once', (
      tester,
    ) async {
      final harness = await open(tester);
      await tapKey(tester, 'onboarding-language-en');
      expect(harness.current.language, AppLanguage.en);
      expect(harness.current.digits, DigitStyle.latin);
      expect(text(tester, 'onboarding-progress-text'), 'Step 1 of 3');
      expect(find.text('Next'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('onboarding-card'))),
        ),
        TextDirection.ltr,
      );
      await tapKey(tester, 'onboarding-language-fa');
      expect(harness.current.language, AppLanguage.fa);
      expect(harness.current.digits, DigitStyle.persian);
      expect(find.text('بعدی'), findsOneWidget);
    });
  });

  group('language step: all languages', () {
    testWidgets('lists every language by its own name', (tester) async {
      await open(tester);
      for (final language in AppLanguage.values) {
        expect(
          find.byKey(Key('onboarding-language-${language.name}')),
          findsOneWidget,
        );
        expect(find.text(language.nativeName), findsOneWidget);
      }
    });

    for (final language in AppLanguage.values) {
      testWidgets('${language.name}: switches the UI, direction and digits', (
        tester,
      ) async {
        final harness = await open(tester);
        await tapKey(tester, 'onboarding-language-${language.name}');
        expect(harness.current.language, language);
        expect(harness.current.digits, language.digits);
        expect(
          Directionality.of(
            tester.element(find.byKey(const Key('onboarding-card'))),
          ),
          language.rtl ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(tester.takeException(), isNull);
      });
    }

    test('each language comes with its natural digits', () {
      expect(AppLanguage.fa.digits, DigitStyle.persian);
      expect(AppLanguage.ur.digits, DigitStyle.persian);
      expect(AppLanguage.ar.digits, DigitStyle.arabic);
      for (final language in [
        AppLanguage.en,
        AppLanguage.tr,
        AppLanguage.az,
        AppLanguage.id,
        AppLanguage.fr,
      ]) {
        expect(language.digits, DigitStyle.latin);
      }
    });
  });

  group('city step: search the world online', () {
    late FakePlaceSearch search;

    setUp(() => search = FakePlaceSearch());

    Future<AppHarness> openOnline(WidgetTester tester) async {
      final harness = await open(
        tester,
        settings: englishSettings,
        overrides: [placeSearchProvider.overrideWithValue(search)],
      );
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-mode-online');
      return harness;
    }

    Future<void> find0(WidgetTester tester, String text) async {
      await tester.enterText(
        find.byKey(const Key('onboarding-place-field')),
        text,
      );
      await tapKey(tester, 'onboarding-place-button');
    }

    testWidgets('the list is the default and both ways are offered', (
      tester,
    ) async {
      await open(tester, settings: englishSettings);
      await tapKey(tester, 'onboarding-next');
      expect(find.byKey(const Key('onboarding-mode-list')), findsOneWidget);
      expect(find.byKey(const Key('onboarding-search')), findsOneWidget);
      expect(find.byKey(const Key('onboarding-place-field')), findsNothing);
      expect(search.queries, isEmpty);
    });

    testWidgets('the online way explains the single use of the internet', (
      tester,
    ) async {
      await openOnline(tester);
      expect(find.byKey(const Key('onboarding-place-notice')), findsOneWidget);
      expect(find.byKey(const Key('onboarding-search')), findsNothing);
      expect(
        find.textContaining('only for this search'),
        findsOneWidget,
        reason: 'the step text says the internet is needed once',
      );
      expect(search.queries, isEmpty);
    });

    testWidgets('search, choose: the place becomes the active location', (
      tester,
    ) async {
      final harness = await openOnline(tester);
      await find0(tester, 'Mumbai, India');
      expect(search.settlementFlags, [true]);
      await tapKey(tester, 'onboarding-place-result-0');
      final active = harness.current.activeLocation;
      expect(active.kind, LocationKind.custom);
      expect(active.name, 'Mumbai');
      expect(active.zoneId, 'Asia/Kolkata');
      expect(active.elevationMeters, 9);
      expect(text(tester, 'onboarding-selected'), 'Selected: Mumbai');
      expect(search.detailsCalls, 1);
    });

    testWidgets('choosing the same place twice keeps one saved location', (
      tester,
    ) async {
      final harness = await openOnline(tester);
      await find0(tester, 'Mumbai');
      await tapKey(tester, 'onboarding-place-result-0');
      final count = harness.current.locations.length;
      await tapKey(tester, 'onboarding-place-result-0');
      expect(harness.current.locations.length, count);
    });

    testWidgets('a zone the app does not know is explained and not saved', (
      tester,
    ) async {
      search.detailsResult = const PlaceDetails(zoneId: 'Mars/Olympus');
      final harness = await openOnline(tester);
      final before = harness.current.locations.length;
      await find0(tester, 'Mumbai');
      await tapKey(tester, 'onboarding-place-result-0');
      expect(harness.current.locations.length, before);
      expect(
        find.byKey(const Key('onboarding-place-unusable')),
        findsOneWidget,
      );
    });

    testWidgets('offline: the message is shown and the list still works', (
      tester,
    ) async {
      search.failure = const PlaceSearchException(PlaceSearchFailure.offline);
      final harness = await openOnline(tester);
      await find0(tester, 'Mumbai');
      expect(find.byKey(const Key('onboarding-place-message')), findsOneWidget);
      await tapKey(tester, 'onboarding-mode-list');
      expect(find.byKey(const Key('onboarding-search')), findsOneWidget);
      expect(harness.current.activeLocation.kind, LocationKind.builtin);
    });

    for (final language in AppLanguage.values) {
      testWidgets('${language.name}: the online step fits a small window', (
        tester,
      ) async {
        final harness = await open(
          tester,
          settings: AppSettings(language: language, digits: language.digits),
          size: const Size(800, 560),
          overrides: [placeSearchProvider.overrideWithValue(search)],
        );
        await tapKey(tester, 'onboarding-next');
        await tapKey(tester, 'onboarding-mode-online');
        await find0(tester, 'Mumbai');
        expect(tester.takeException(), isNull);
        expect(harness.current.language, language);
      });
    }
  });

  group('city step', () {
    testWidgets('Tehran is preselected and the empty search lists centres', (
      tester,
    ) async {
      await open(tester);
      await tapKey(tester, 'onboarding-next');
      expect(text(tester, 'onboarding-selected'), 'مکان انتخاب‌شده: تهران');
      expect(find.byKey(const Key('onboarding-city-1')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('onboarding-city-1')),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );
    });

    testWidgets('typing searches live and selecting adds and activates', (
      tester,
    ) async {
      final harness = await open(tester);
      await tapKey(tester, 'onboarding-next');
      final mashhad = repo.search('مشهد').first;

      await tester.enterText(
        find.byKey(const Key('onboarding-search')),
        'مشهد',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(Key('onboarding-city-${mashhad.id}')), findsOneWidget);
      // The search ignores letter variants: Arabic yeh/kaf spellings match.
      await tester.enterText(
        find.byKey(const Key('onboarding-search')),
        'مشهد',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(Key('onboarding-city-${mashhad.id}')));
      await tester.pumpAndSettle();
      expect(harness.current.activeLocationId, 'city:${mashhad.id}');
      expect(harness.current.locations.length, 2);
      expect(harness.current.activeLocation.cityId, mashhad.id);
      expect(text(tester, 'onboarding-selected'), 'مکان انتخاب‌شده: مشهد');

      // Choosing an already saved city only activates it.
      await tester.enterText(
        find.byKey(const Key('onboarding-search')),
        'تهران',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('onboarding-city-1')));
      await tester.pumpAndSettle();
      expect(harness.current.activeLocationId, 'city:1');
      expect(harness.current.locations.length, 2);
    });

    testWidgets('English names are searchable too', (tester) async {
      final harness = await open(tester, settings: englishSettings);
      await tapKey(tester, 'onboarding-next');
      final shiraz = repo.search('shiraz').first;
      await tester.enterText(
        find.byKey(const Key('onboarding-search')),
        'shiraz',
      );
      await tester.pumpAndSettle();
      expect(find.text('Shiraz'), findsWidgets);
      await tester.tap(find.byKey(Key('onboarding-city-${shiraz.id}')));
      await tester.pumpAndSettle();
      expect(harness.current.activeLocation.cityId, shiraz.id);
      expect(text(tester, 'onboarding-selected'), 'Selected: Shiraz');
    });

    testWidgets('province chips narrow the list', (tester) async {
      await open(tester);
      await tapKey(tester, 'onboarding-next');
      final mashhad = repo.search('مشهد').first;
      final province = mashhad.provinceId;
      final inProvince = repo.citiesOf(province);
      expect(inProvince.length, greaterThan(1));

      final chip = find.byKey(Key('onboarding-province-$province'));
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      // The first cities of the province are listed; Tehran is not.
      expect(
        find.byKey(Key('onboarding-city-${inProvince.first.id}')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('onboarding-city-1')), findsNothing);

      // A search inside the province still filters by province.
      await tester.enterText(
        find.byKey(const Key('onboarding-search')),
        'مشهد',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(Key('onboarding-city-${mashhad.id}')), findsOneWidget);

      // Back to all provinces with an empty search: the province centres.
      await tester.enterText(find.byKey(const Key('onboarding-search')), '');
      await tester.pumpAndSettle();
      final all = find.byKey(const Key('onboarding-province-all'));
      await tester.ensureVisible(all);
      await tester.pumpAndSettle();
      await tester.tap(all);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('onboarding-city-1')), findsOneWidget);
    });

    testWidgets('no result shows a message, the query survives a step trip', (
      tester,
    ) async {
      await open(tester);
      await tapKey(tester, 'onboarding-next');
      await tester.enterText(
        find.byKey(const Key('onboarding-search')),
        'zzzqqq',
      );
      await tester.pumpAndSettle();
      expect(find.text('شهری پیدا نشد.'), findsOneWidget);
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-back');
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('onboarding-search')))
            .controller!
            .text,
        'zzzqqq',
      );
    });
  });

  group('azan step', () {
    testWidgets('the preview button calls the injected function', (
      tester,
    ) async {
      var previews = 0;
      await open(
        tester,
        overrides: [
          onboardingPreviewProvider.overrideWithValue(() async {
            previews++;
          }),
        ],
      );
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-preview');
      expect(previews, 1);
    });

    testWidgets('the default preview plays the bundled azan and the button '
        'turns into Stop (it used to do nothing)', (tester) async {
      final audio = FakeAudioOutput();
      final harness = await open(
        tester,
        overrides: [audioOutputProvider.overrideWithValue(audio)],
      );
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-preview');
      expect(tester.takeException(), isNull);
      expect(audio.plays.single.sound, SoundRef.defaultAzan);
      expect(find.byKey(const Key('onboarding-stop')), findsOneWidget);
      expect(harness.current.onboardingCompleted, isFalse);

      await tapKey(tester, 'onboarding-stop');
      expect(audio.stopCount, 1);
      expect(find.byKey(const Key('onboarding-preview')), findsOneWidget);
    });

    testWidgets('a failing preview does not crash the step', (tester) async {
      final audio = FakeAudioOutput()..failAll = true;
      await open(
        tester,
        overrides: [audioOutputProvider.overrideWithValue(audio)],
      );
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-preview');
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('onboarding-preview')), findsOneWidget);
    });

    testWidgets('while playing a Stop button replaces the preview', (
      tester,
    ) async {
      final fake = FakePlayback(const AzanPlaybackState(playing: true));
      await open(
        tester,
        overrides: [azanPlaybackProvider.overrideWith(() => fake)],
      );
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-next');
      expect(find.byKey(const Key('onboarding-preview')), findsNothing);
      await tapKey(tester, 'onboarding-stop');
      expect(fake.stops, 1);
      expect(find.byKey(const Key('onboarding-preview')), findsOneWidget);
    });

    testWidgets('names the bundled azan and offers to choose a file', (
      tester,
    ) async {
      await open(tester);
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-next');
      expect(text(tester, 'onboarding-azan-sound'), 'اذان پیش‌فرض برنامه');
      expect(find.byKey(const Key('onboarding-choose-azan')), findsOneWidget);
      expect(find.byKey(const Key('onboarding-bundled-azan')), findsNothing);
    });

    testWidgets('a chosen file becomes the azan of all five prayers, is '
        'what the preview plays, and can be given up again', (tester) async {
      const file = SoundRef.file(r'C:\Sounds\my azan.mp3');
      final audio = FakeAudioOutput();
      final harness = await open(
        tester,
        overrides: [
          audioOutputProvider.overrideWithValue(audio),
          fileDialogsProvider.overrideWithValue(
            FakeFileDialogs(soundPath: file.value),
          ),
        ],
      );
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-next');
      final before = harness.current.azan;

      await tapKey(tester, 'onboarding-choose-azan');
      final chosen = harness.current.azan;
      expect(chosen.perPrayer.keys, AzanSettings.azanPrayers);
      for (final prayer in AzanSettings.azanPrayers) {
        expect(chosen.perPrayer[prayer]!.sound, file);
        // Only the sound changes.
        expect(
          chosen.perPrayer[prayer]!.enabled,
          before.perPrayer[prayer]!.enabled,
        );
        expect(
          chosen.perPrayer[prayer]!.volume,
          before.perPrayer[prayer]!.volume,
        );
      }
      expect(text(tester, 'onboarding-azan-sound'), contains('my azan.mp3'));
      expect(harness.current.onboardingCompleted, isFalse);

      await tapKey(tester, 'onboarding-preview');
      expect(audio.plays.single.sound, file);

      // Going back to the bundled azan stops the preview of the file.
      await tapKey(tester, 'onboarding-bundled-azan');
      expect(audio.stopCount, 1);
      expect(harness.current.azan.sharedSound, SoundRef.defaultAzan);
      expect(find.byKey(const Key('onboarding-bundled-azan')), findsNothing);
      await tapKey(tester, 'onboarding-preview');
      expect(audio.plays.last.sound, SoundRef.defaultAzan);
    });

    testWidgets('a cancelled file dialog changes nothing', (tester) async {
      final harness = await open(
        tester,
        overrides: [fileDialogsProvider.overrideWithValue(FakeFileDialogs())],
      );
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-choose-azan');
      expect(harness.current.azan.sharedSound, SoundRef.defaultAzan);
      expect(find.byKey(const Key('onboarding-bundled-azan')), findsNothing);
    });

    testWidgets('no file button where the app cannot read files', (
      tester,
    ) async {
      await open(
        tester,
        overrides: [
          platformCapabilitiesProvider.overrideWithValue(
            PlatformCapabilities.web,
          ),
        ],
      );
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-next');
      expect(find.byKey(const Key('onboarding-preview')), findsOneWidget);
      expect(find.byKey(const Key('onboarding-choose-azan')), findsNothing);
    });

    testWidgets('the start-with-Windows switch writes its setting', (
      tester,
    ) async {
      final harness = await open(tester);
      await tapKey(tester, 'onboarding-next');
      await tapKey(tester, 'onboarding-next');
      expect(harness.current.window.launchAtStartup, isFalse);
      await tapKey(tester, 'onboarding-startup');
      expect(harness.current.window.launchAtStartup, isTrue);
      await tapKey(tester, 'onboarding-startup');
      expect(harness.current.window.launchAtStartup, isFalse);
    });
  });

  group('layout', () {
    for (final locale in ['fa', 'en']) {
      for (final dark in [false, true]) {
        for (final size in [const Size(1200, 800), const Size(800, 560)]) {
          for (final scale in [1.0, 2.0]) {
            testWidgets('$locale ${dark ? 'dark' : 'light'} '
                '${size.width.toInt()}x${size.height.toInt()} x$scale '
                'has no overflow on every step', (tester) async {
              await open(
                tester,
                settings: locale == 'fa' ? persianSettings : englishSettings,
                size: size,
                textScale: scale,
                brightness: dark ? Brightness.dark : Brightness.light,
              );
              for (var step = 0; step < 3; step++) {
                final ex = tester.takeException();
                expect(ex, isNull, reason: 'step ${step + 1}: $ex');
                expect(
                  find.byKey(const Key('onboarding-card')),
                  findsOneWidget,
                );
                if (step < 2) await tapKey(tester, 'onboarding-next');
              }
              final ex = tester.takeException();
              expect(ex, isNull, reason: '$ex');
            });
          }
        }
      }
    }
  });
}
