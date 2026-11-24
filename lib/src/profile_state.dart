import 'package:flutter/foundation.dart' show immutable;

/// Why the last look at someone on screen ended with no profile had.
enum ProfileFailure {
  /// The phone had no net.
  offline,

  /// The server couldn't be reached (a timeout).
  unreachable,

  /// The server refused the read, or it broke.
  refused,

  /// It came, but the cache couldn't keep it.
  notSaved,

  /// An earlier failure's next try isn't due yet.
  retryLater,
}

/// What ProfileBuilder builds with: the profile, and why the last look had none.
@immutable
class ProfileState<T> {
  /// See each field.
  const ProfileState({this.profile, this.failure});

  /// Null while there is none; an empty one when they have none.
  final T? profile;

  /// Why the last look ended with none had; null when it didn't.
  final ProfileFailure? failure;

  /// The last look ended with none had: a placeholder stops moving.
  bool get failed => failure != null;
}
