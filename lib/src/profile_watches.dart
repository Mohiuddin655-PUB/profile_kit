import 'dart:async' show Timer, unawaited;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;

import '../error_codes/profile_errors.dart';
import '../keys/profile_copy_keys.dart';
import 'profile_config.dart';
import 'profile_copies.dart';
import 'profile_loads.dart';
import 'profile_retries.dart';
import 'profile_state.dart';
import 'profile_watch.dart';

/// On screen: one listener of the time a person, however many views, and a
/// look each time a view comes or a time is heard. On screen means with the app in front: the app going to the
/// background is every view leaving, so each listener stays unwatchGrace and stops; coming back, each view still there
/// is seen again.
class ProfileWatches<T> {
  /// [_loads] given later, as it shows what this keeps.
  ProfileWatches(this._config, this._copies, this._retries, this._loads) {
    final state = WidgetsBinding.instance.lifecycleState;
    _front = state != AppLifecycleState.hidden && state != AppLifecycleState.paused && state != AppLifecycleState.detached;
    _lifecycle = AppLifecycleListener(onHide: _hide, onShow: _show);
  }

  final ProfileConfig<T> _config;
  final ProfileCopies<T> _copies;
  final ProfileRetries _retries;
  final ProfileLoads<T> Function() _loads;
  final _watched = <String, ProfileWatch<T>>{};
  late final AppLifecycleListener _lifecycle;
  bool _front = true;

  /// [uid] is on some screen, or in their grace.
  bool has(String uid) => _watched.containsKey(uid);

  /// The time heard for [uid] on screen; null when none was.
  (Object?,)? heardOf(String uid) => switch (_watched[uid]) {
    final ProfileWatch<T> watched when watched.heard => (watched.time,),
    _ => null,
  };

  /// A new copy of [uid], for their views.
  void show(String uid, Map<String, Object?> copy) => _watched[uid]?.update(copy);

  /// See PublicProfiles.watch.
  ValueListenable<T?> watch(String uid) {
    var watched = _watched[uid];
    if (watched == null) {
      final copy = _copies.read(uid);
      watched = ProfileWatch<T>(_copies, copy);
      _watched[uid] = watched;
    }
    watched.closing?.cancel();
    watched.screens++;
    // In the background it is as off screen: listened to again only at the front.
    if (_front) {
      _listen(uid, watched);
    } else {
      watched.closing = Timer(_config.unwatchGrace, watched.pause);
    }
    // Each view looks: a time heard while none was on screen is looked at now.
    unawaited(_refresh(uid));
    return watched.profile;
  }

  /// See PublicProfiles.unwatch.
  void unwatch(String uid) {
    final watched = _watched[uid];
    if (watched == null || watched.screens == 0) return;

    watched.screens--;
    if (watched.screens > 0) return;
    watched.closing?.cancel();
    watched.closing = Timer(_config.unwatchGrace, () {
      _watched.remove(uid);
      watched.close();
    });
  }

  /// See PublicProfiles.stateOf.
  ValueListenable<ProfileState<T>> stateOf(String uid) => _watched[uid]?.state ?? ValueNotifier(_copies.stateOf(_copies.read(uid), null));

  /// See PublicProfiles.failureOf.
  ValueListenable<ProfileFailure?> failureOf(String uid) => _watched[uid]?.failure ?? ValueNotifier(null);

  /// Nothing is listened to any more; the views are let go.
  void stop() {
    for (final watched in _watched.values) {
      watched.close();
    }
    _watched.clear();
  }

  /// Not used any more.
  void dispose() {
    stop();
    _lifecycle.dispose();
  }

  void _listen(String uid, ProfileWatch<T> watched) {
    watched.updates ??= _config.remote
        .times(uid)
        .listen((time) => _heard(uid, time), onError: (Object error, StackTrace stack) => _loads().failed(error, stack, ProfileErrors.listen));
  }

  /// Every view left the screen: each person followed keeps listening unwatchGrace, nothing is read, then stops; their
  /// views stay, for the front.
  void _hide() {
    _front = false;
    for (final watched in _watched.values) {
      if (watched.screens == 0) continue;
      watched.closing?.cancel();
      watched.closing = Timer(_config.unwatchGrace, watched.pause);
    }
  }

  /// Each view still open is seen again: listened to, if stopped, and looked at.
  void _show() {
    _front = true;
    for (final MapEntry(key: uid, value: watched) in _watched.entries) {
      if (watched.screens == 0) continue;
      watched.closing?.cancel();
      _listen(uid, watched);
      unawaited(_refresh(uid));
    }
  }

  void _heard(String uid, Object? time) {
    final watched = _watched[uid];
    if (watched == null) return;
    watched.heard = true;
    watched.time = time;
    unawaited(_refresh(uid));
  }

  /// On screen with a time heard: read only when the cache is behind and a new update, or a due retry, allows it.
  Future<void> _refresh(String uid) async {
    // A load already running may bring this very time.
    await _loads().running(uid);

    final watched = _watched[uid];
    if (watched == null || watched.screens == 0 || !_front) return;
    // Offline no time comes, so the view isn't left waiting for one.
    if (!_config.online()) return watched.missed(ProfileFailure.offline);
    if (!watched.heard) return;
    // The cache itself, as keep may have filled it since: then it is what shows.
    final cache = _copies.read(uid);
    if (ProfileCopies.isLatest(cache, watched.time)) {
      if (cache != null && cache[ProfileCopyKeys.time] != watched.copy?[ProfileCopyKeys.time]) watched.update(cache);
      return;
    }
    if (!_retries.allows(uid, watched.time)) return watched.missed(ProfileFailure.retryLater);

    if (await _loads().load(uid, watched.time) == null) watched.missed(_loads().failureOf(uid) ?? ProfileFailure.unreachable);
  }
}
