import 'dart:async' show StreamSubscription, Timer, unawaited;

import 'package:flutter/foundation.dart' show ValueNotifier;

/// Someone on screen, as PublicProfiles follows them: their profile, an empty one when they have none.
class ProfileWatch<T> {
  /// Starts from the cache's [copy], given as [given].
  ProfileWatch(this.copy, T? given) : profile = ValueNotifier(given);

  /// The copy shown now.
  Map<String, Object?>? copy;

  /// Their profile, changing as it changes.
  final ValueNotifier<T?> profile;

  /// The last look at them on screen ended with no profile had: offline, a failed load, or no retry due yet.
  final failed = ValueNotifier(false);

  /// How many screens show them.
  int screens = 0;

  /// A time was heard from the backend.
  bool heard = false;

  /// The last time heard.
  Object? time;

  /// The listener of their time.
  StreamSubscription<Object?>? updates;

  /// Closes the listener after the grace, once no screen shows them.
  Timer? closing;

  /// A new copy, given as [given].
  void update(Map<String, Object?> next, T? given) {
    copy = next;
    profile.value = given;
    failed.value = false;
  }

  /// The look at them ended with no profile had.
  void missed() => failed.value = true;

  /// Listening stops, the views stay: the app is in the background. The time heard is let go, so the look at the
  /// front waits for the one heard then.
  void pause() {
    unawaited(updates?.cancel());
    updates = null;
    heard = false;
  }

  /// Nothing is listened to any more.
  void close() {
    closing?.cancel();
    unawaited(updates?.cancel());
  }
}
