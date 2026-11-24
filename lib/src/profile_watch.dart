import 'dart:async' show StreamSubscription, Timer, unawaited;

import 'package:flutter/foundation.dart' show ValueNotifier;

import 'profile_copies.dart';
import 'profile_state.dart';

/// Someone on screen, as PublicProfiles follows them: their profile, an empty one when they have none.
class ProfileWatch<T> {
  /// Starts from the cache's [copy].
  ProfileWatch(this._copies, this.copy) : profile = ValueNotifier(_copies.givenOf(copy)), state = ValueNotifier(_copies.stateOf(copy, null));

  final ProfileCopies<T> _copies;

  /// The copy shown now.
  Map<String, Object?>? copy;

  /// Their profile, changing as it changes.
  final ValueNotifier<T?> profile;

  /// Why the last look at them on screen ended with no profile had; null when it didn't.
  final failure = ValueNotifier<ProfileFailure?>(null);

  /// Both, as ProfileBuilder shows them.
  final ValueNotifier<ProfileState<T>> state;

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

  /// A new copy.
  void update(Map<String, Object?> next) {
    copy = next;
    profile.value = _copies.givenOf(next);
    failure.value = null;
    state.value = _copies.stateOf(next, null);
  }

  /// The look at them ended with no profile had, for [reason].
  void missed(ProfileFailure reason) {
    failure.value = reason;
    // A profile had stays as it shows; only none had says why.
    if (copy == null) state.value = ProfileMissing<T>(reason);
  }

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
