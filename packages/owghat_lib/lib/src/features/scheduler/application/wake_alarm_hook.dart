import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prayer_core/prayer_core.dart';

/// Runs a due wake-up alarm event. The dispatcher forwards every
/// `EventKind.wakeAlarm` event (decision `fire` or `fireLate`) here.
///
/// The default does nothing; the wake-up feature overrides it.
final wakeAlarmHandlerProvider =
    Provider<Future<void> Function(ScheduledEvent event)>(
      (ref) => (event) async {},
    );

/// Whether a wake-up alarm is ringing now. The alert of sunrise, sunset or
/// Islamic midnight does not sound over it: both use the one audio output,
/// and the alert would cut the alarm short.
///
/// The default says no; the wake-up feature overrides it.
final wakeAlarmRingingProvider = Provider<bool>((ref) => false);
