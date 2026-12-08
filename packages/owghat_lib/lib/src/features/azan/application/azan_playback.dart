import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:owghat_lib/src/core/platform/audio_output.dart';
import 'package:owghat_lib/src/core/platform/platform_providers.dart';
import 'package:owghat_lib/src/features/azan/domain/azan_volume.dart';
import 'package:owghat_lib/src/features/settings/application/settings_controller.dart';
import 'package:owghat_lib/src/features/settings/domain/app_settings.dart';
import 'package:owghat_lib/src/features/settings/domain/sound_ref.dart';
import 'package:prayer_core/prayer_core.dart';

/// What the azan player is doing right now.
@immutable
class AzanPlaybackState {
  /// Creates a state.
  const AzanPlaybackState({
    this.playing = false,
    this.prayer,
    this.position = Duration.zero,
    this.duration,
  });

  /// Whether an azan (or preview) is playing.
  final bool playing;

  /// The prayer being played, or null for a preview or when idle.
  final Prayer? prayer;

  /// How far into the sound we are.
  final Duration position;

  /// Length of the sound if known.
  final Duration? duration;

  @override
  bool operator ==(Object other) =>
      other is AzanPlaybackState &&
      other.playing == playing &&
      other.prayer == prayer &&
      other.position == position &&
      other.duration == duration;

  @override
  int get hashCode => Object.hash(playing, prayer, position, duration);
}

/// How an attempt to play an azan ended.
enum AzanPlayResult {
  /// The requested sound is playing.
  played,

  /// The requested sound could not be played; a bundled sound is playing
  /// instead (the azan, or the melody when the azan could not be played
  /// either).
  playedFallback,

  /// Nothing could be played.
  failed,
}

/// Controls and reports azan playback.
///
/// CONTRACT used by the UI: watch the state, call `stop()`. The audio-device
/// logic (volume, fade-in, fallback sound) lives here; this class never
/// throws to its callers: a sound that cannot be played falls back to the
/// bundled default azan, and if even that fails the failure is returned as
/// [AzanPlayResult.failed] and logged.
class AzanPlaybackController extends Notifier<AzanPlaybackState> {
  static final Logger _log = Logger('AzanPlayback');

  StreamSubscription<AudioPlaybackState>? _subscription;
  AudioOutput? _subscribedTo;

  /// Bumped by every start and stop, so late results of an older request are
  /// ignored.
  int _session = 0;

  /// Whether the current sound is an azan or a preview (the chime is not
  /// tracked: it is short and does not show in the UI).
  bool _tracking = false;

  /// Whether the current session is known to be playing on the device: a
  /// `playing` event arrived, or `play` returned. Until then an "ended" report
  /// can only belong to the sound that was playing before, and is ignored.
  bool _confirmed = false;

  /// Whether the current session is a preview. A preview is ended by the
  /// position reports once it has played for [azanPreviewLimit], so testing a
  /// full-length azan does not keep the "stop" button up for minutes. (It is
  /// driven by the audio output's own position events, not by a timer.)
  bool _isPreview = false;

  /// The sound of the tracked session and how it was requested, so that an
  /// asynchronous playback failure can fall back to the default sound.
  SoundRef? _sound;
  double _volume = 1;
  Duration _fadeIn = Duration.zero;

  /// Whether the bundled azan may stand in for a sound that cannot be
  /// played. False for an alert: at sunrise the melody plays instead.
  bool _azanFallback = true;

  @override
  AzanPlaybackState build() {
    ref.onDispose(() {
      unawaited(_subscription?.cancel());
      _subscription = null;
      _subscribedTo = null;
    });
    return const AzanPlaybackState();
  }

  /// Plays the azan of [prayer] with the sound and volume of the settings:
  /// master volume times the prayer volume, with the optional fade-in.
  ///
  /// Mute and the master switch are decided by the caller; this plays.
  Future<AzanPlayResult> playAzan(Prayer prayer) {
    final azan = ref.read(settingsProvider).azan;
    final perPrayer = azan.perPrayer[prayer] ?? const PrayerAzan();
    return _start(
      sound: perPrayer.sound,
      volume: effectiveAzanVolume(
        master: azan.masterVolume,
        perPrayer: perPrayer.volume,
      ),
      fadeIn: fadeInFor(azan),
      prayer: prayer,
    );
  }

  /// Plays the alert of [time] (sunrise, sunset or Islamic midnight) with
  /// its sound and volume, like an azan: master volume times its own, with
  /// the optional fade-in. A sound that cannot be played is replaced by the
  /// bundled melody, never by the azan.
  ///
  /// Mute, and whether an azan is sounding, are decided by the caller.
  Future<AzanPlayResult> playTimeAlert(Prayer time) {
    final azan = ref.read(settingsProvider).azan;
    final alert = azan.alertOf(time);
    return _start(
      sound: alert.sound,
      volume: effectiveAzanVolume(
        master: azan.masterVolume,
        perPrayer: alert.volume,
      ),
      fadeIn: fadeInFor(azan),
      prayer: time,
      azanFallback: false,
    );
  }

  /// Plays [sound] for the settings screen, at the master volume times
  /// [volume] (0 to 1). With [azanFallback] off (the sound of an alert) a
  /// missing file is replaced by the melody instead of the azan.
  ///
  /// A preview ends by itself after [azanPreviewLimit].
  Future<AzanPlayResult> preview(
    SoundRef sound, {
    double volume = 1,
    bool azanFallback = true,
  }) {
    final azan = ref.read(settingsProvider).azan;
    return _start(
      sound: sound,
      volume: effectiveAzanVolume(master: azan.masterVolume, perPrayer: volume),
      fadeIn: fadeInFor(azan),
      limit: true,
      azanFallback: azanFallback,
    );
  }

  /// Plays the short reminder chime at the master volume. Skipped while an
  /// azan or preview is playing; never changes [state].
  Future<void> playChime() async {
    if (_tracking) return;
    final azan = ref.read(settingsProvider).azan;
    try {
      await ref
          .read(audioOutputProvider)
          .play(SoundRef.chime, volume: azan.masterVolume.clamp(0, 1));
    } on Object catch (error, stack) {
      _log.warning('The reminder chime could not be played', error, stack);
    }
  }

  /// Stops whatever is playing. A no-op when idle.
  Future<void> stop() async {
    if (!_tracking && !state.playing) return;
    _session++;
    _tracking = false;
    _confirmed = false;
    _isPreview = false;
    _sound = null;
    state = const AzanPlaybackState();
    _log.info('Stopped');
    try {
      await ref.read(audioOutputProvider).stop();
    } on Object catch (error, stack) {
      _log.warning('Stopping the audio failed', error, stack);
    }
  }

  Future<AzanPlayResult> _start({
    required SoundRef sound,
    required double volume,
    required Duration fadeIn,
    Prayer? prayer,
    bool limit = false,
    bool azanFallback = true,
  }) async {
    final output = ref.read(audioOutputProvider);
    _listenTo(output);
    final session = ++_session;
    _tracking = true;
    _confirmed = false;
    _isPreview = limit;
    _sound = sound;
    _volume = volume;
    _fadeIn = fadeIn;
    _azanFallback = azanFallback;
    state = AzanPlaybackState(playing: true, prayer: prayer);
    _log.info(
      'Start ${prayer?.name ?? 'preview'}: $sound '
      'volume=${volume.toStringAsFixed(2)} fadeIn=${fadeIn.inSeconds}s',
    );

    var usedFallback = false;
    SoundRef? attempt = sound;
    while (attempt != null) {
      try {
        await output.play(attempt, volume: volume, fadeIn: fadeIn);
        break;
      } on Object catch (error, stack) {
        _log.warning('Playing $attempt failed', error, stack);
        if (session != _session) return AzanPlayResult.failed;
        attempt = _fallbackFor(attempt);
        if (attempt == null) return _giveUp(session);
        usedFallback = true;
        _sound = attempt;
      }
    }
    if (session != _session) return AzanPlayResult.played;
    _confirmed = true;
    final length = output.duration;
    if (length != null && state.duration == null) {
      state = AzanPlaybackState(
        playing: true,
        prayer: state.prayer,
        position: state.position,
        duration: length,
      );
    }
    return usedFallback ? AzanPlayResult.playedFallback : AzanPlayResult.played;
  }

  /// What to play when [failed] could not be played: the bundled azan for
  /// a file, the melody for the bundled azan, and nothing after that. An
  /// alert goes straight to the melody.
  SoundRef? _fallbackFor(SoundRef failed) {
    if (failed == SoundRef.melody) return null;
    if (!_azanFallback || failed == SoundRef.defaultAzan) {
      return SoundRef.melody;
    }
    return SoundRef.defaultAzan;
  }

  AzanPlayResult _giveUp(int session) {
    if (session == _session) {
      _tracking = false;
      _confirmed = false;
      _isPreview = false;
      _sound = null;
      state = const AzanPlaybackState();
    }
    return AzanPlayResult.failed;
  }

  void _listenTo(AudioOutput output) {
    if (identical(_subscribedTo, output)) return;
    unawaited(_subscription?.cancel());
    _subscribedTo = output;
    _subscription = output.states.listen(_onAudio);
  }

  void _onAudio(AudioPlaybackState audio) {
    if (!_tracking) return;
    switch (audio.status) {
      case AudioStatus.playing:
        _confirmed = true;
        if (_isPreview && audio.position >= azanPreviewLimit) {
          _log.info('Preview limit reached');
          unawaited(stop());
          break;
        }
        state = AzanPlaybackState(
          playing: true,
          prayer: state.prayer,
          // Whole seconds only, so the UI does not rebuild ten times a second.
          position: Duration(seconds: audio.position.inSeconds),
          duration: audio.duration ?? state.duration,
        );
      case AudioStatus.completed:
        // A "completed" that arrives before this session is known to be
        // playing is left over from the previous sound.
        if (!_confirmed) {
          _log.fine('Ignored an "ended" report from the previous sound');
          break;
        }
        _log.info('Finished');
        _tracking = false;
        _confirmed = false;
        _isPreview = false;
        _sound = null;
        state = const AzanPlaybackState();
      case AudioStatus.failed:
        unawaited(_recoverFromFailure());
      case AudioStatus.stopped:
        // Our own stop() already reset the state; a "stopped" that arrives
        // while a new sound is starting belongs to the sound it replaced.
        break;
    }
  }

  Future<void> _recoverFromFailure() async {
    final failed = _sound;
    if (failed == null) return;
    final session = _session;
    final fallback = _fallbackFor(failed);
    if (fallback == null) {
      _giveUp(session);
      return;
    }
    _log.warning('Playback of $failed failed; falling back to $fallback');
    _sound = fallback;
    try {
      await ref
          .read(audioOutputProvider)
          .play(fallback, volume: _volume, fadeIn: _fadeIn);
    } on Object catch (error, stack) {
      // The start of a sound failed outright (a later failure comes back
      // here through the audio state): try what is left.
      _log.warning('Playing $fallback failed', error, stack);
      if (session == _session) await _recoverFromFailure();
    }
  }
}

/// Provider of the azan playback state and controller.
final azanPlaybackProvider =
    NotifierProvider<AzanPlaybackController, AzanPlaybackState>(
      AzanPlaybackController.new,
    );
