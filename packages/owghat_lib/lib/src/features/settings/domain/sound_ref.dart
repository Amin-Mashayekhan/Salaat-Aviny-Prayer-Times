import 'package:flutter/foundation.dart';

/// Reference to a sound: a bundled asset or a file chosen by the user.
@immutable
class SoundRef {
  /// A bundled sound, by id (for example `azan`).
  const SoundRef.asset(String id) : kind = SoundKind.asset, value = id;

  /// A file on disk, by absolute path.
  const SoundRef.file(String path) : kind = SoundKind.file, value = path;

  /// Parses `asset:<id>` or `file:<path>`; anything else is [fallback], the
  /// default of whatever the sound belongs to (the azan of a prayer, or the
  /// melody of a wake-up alarm).
  ///
  /// Up to version 1.1.0 the app had one bundled sound, `asset:azan_default`,
  /// a melody that stood in for the azan and was the default of both. Stored
  /// settings that still name it get the present default instead, so a
  /// prayer that was left on the default now plays the real azan and an
  /// alarm keeps the melody.
  factory SoundRef.parse(String? text, {SoundRef fallback = defaultAzan}) {
    if (text != null && text != _legacyDefault) {
      if (text.startsWith('asset:') && text.length > 6) {
        return SoundRef.asset(text.substring(6));
      }
      if (text.startsWith('file:') && text.length > 5) {
        return SoundRef.file(text.substring(5));
      }
    }
    return fallback;
  }

  static const _legacyDefault = 'asset:azan_default';

  /// The bundled azan recording: the default sound of every prayer.
  static const defaultAzan = SoundRef.asset('azan');

  /// The bundled calm melody: the default sound of a wake-up alarm, and what
  /// is played when not even the bundled azan can be.
  static const melody = SoundRef.asset('melody');

  /// The bundled reminder chime.
  static const chime = SoundRef.asset('chime');

  /// Where the sound comes from.
  final SoundKind kind;

  /// Asset id or file path.
  final String value;

  /// The text form stored in settings.
  String get encoded => '${kind.name}:$value';

  @override
  bool operator ==(Object other) =>
      other is SoundRef && other.kind == kind && other.value == value;

  @override
  int get hashCode => Object.hash(kind, value);

  @override
  String toString() => encoded;
}

/// Origin of a [SoundRef].
enum SoundKind {
  /// Bundled with the app.
  asset,

  /// A user file.
  file,
}
