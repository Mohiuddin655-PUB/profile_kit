import 'dart:async' show Timer, unawaited;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;

import '../error_codes/profile_errors.dart';
import '../keys/profile_copy_keys.dart';
import 'profile_config.dart';
import 'profile_copies.dart';
import 'profile_loads.dart';
import 'profile_retries.dart';
import 'profile_uses.dart';
import 'profile_watch.dart';

/// Others' profiles (docs/anom/architectures/*/public_profiles): each kept in the cache with the backend's time it was
/// read at, and read again only when that time is newer than the cache's. [init] once, then [i] or [of].
class PublicProfiles<T> {
  PublicProfiles._(this._config);

  static PublicProfiles<Object?>? _instance;

  /// The one started by [init].
  static PublicProfiles<Object?> get i => _instance ?? (throw StateError('PublicProfiles.init has not been called'));

  /// The one started by [init], as the app's profile type [P].
  static PublicProfiles<P> of<P>() => switch (i) {
    final PublicProfiles<P> profiles => profiles,
    _ => throw StateError('PublicProfiles.init was called with another profile type'),
  };

  /// Starts the package with the app's [config]; once, after the Flutter binding is ready. One for the app, as every
  /// copy shares the cache and its limit.
  static void init<P>(ProfileConfig<P> config) {
    if (_instance != null) throw StateError('PublicProfiles.init was called twice');
    _instance = PublicProfiles<P>._(config);
  }

  final ProfileConfig<T> _config;

  String _me = '';
  late final _copies = ProfileCopies<T>(_config);
  late final _retries = ProfileRetries(_config, () => _me.isNotEmpty);
  late final _uses = ProfileUses(_config, _watched.containsKey, _retries.keyOf);
  late final _loads = ProfileLoads<T>(_config, _copies, _retries, _uses, (uid, copy) => _watched[uid]?.update(copy, _copies.givenOf(copy)));

  /// One confirm a person at a time for each kind of get: latest, and not.
  final _confirming = <String, Future<Map<String, Object?>?>>{};
  final _watched = <String, ProfileWatch<T>>{};

  /// What ProfileBuilder watches by, unless it says otherwise.
  bool get visibleOnly => _config.visibleOnly;

  /// [uid]'s profile. [latest]: the backend's time first, then the cache or the new one; the cache with no net. false:
  /// the cache as it is, loaded only when there is none. An empty one when they have none.
  Future<T?> get(String uid, {bool latest = true}) async {
    if (uid.isEmpty) return null;
    _uses.used(uid);

    if (!latest) {
      final copy = _copies.read(uid);
      if (copy != null) return _copies.givenOf(copy);
      if (!_config.online()) return null;
    } else if (!_config.online()) {
      return _copies.givenOf(_copies.read(uid));
    }

    final confirmed = _confirmOnce(uid, latest: latest);
    final copy = await confirmed.timeout(_config.confirmWait, onTimeout: () => _copies.read(uid) ?? confirmed);
    return _copies.givenOf(copy);
  }

  /// [uid]'s last read was refused or broke, not the phone's problem (the net, a timeout, a failed save).
  bool refused(String uid) => _loads.refused(uid);

  /// [uid]'s profile as the cache has it, nothing asked: null when not kept, an empty one when kept as having none.
  T? cached(String uid) => uid.isEmpty ? null : _copies.givenOf(_copies.read(uid));

  /// [uid] is on screen: their profile, changing as it changes. Each watch needs its [unwatch] (ProfileBuilder does both).
  ValueListenable<T?> watch(String uid) {
    if (uid.isEmpty) return ValueNotifier(null);
    _uses.used(uid);

    var watched = _watched[uid];
    if (watched == null) {
      final copy = _copies.read(uid);
      watched = ProfileWatch<T>(copy, _copies.givenOf(copy));
      _watched[uid] = watched;
      watched.updates = _config.remote
          .times(uid)
          .listen((time) => _heard(uid, time), onError: (Object error, StackTrace stack) => _loads.failed(error, stack, ProfileErrors.listen));
    }

    watched.closing?.cancel();
    watched.screens++;
    // Each view looks: a time heard while none was on screen is looked at now.
    unawaited(_refresh(uid));
    return watched.profile;
  }

  /// [uid] left a screen; once for each [watch]. The listener closes unwatchGrace after the last.
  void unwatch(String uid) {
    final watched = _watched[uid];
    if (watched == null || watched.screens == 0) return;

    watched.screens--;
    if (watched.screens > 0) return;
    watched.closing = Timer(_config.unwatchGrace, () {
      _watched.remove(uid);
      watched.close();
    });
  }

  /// Whether the last look at [uid] on screen ended with no profile had; false when they aren't watched.
  ValueListenable<bool> failedOf(String uid) => _watched[uid]?.failed ?? ValueNotifier(false);

  /// [remote], a profile another read brought (a liked card), kept so it isn't read again. [since]: when that read
  /// started, by the server's clock; kept as its time, with no read of the backend's time.
  Future<void> keep(String uid, Map<String, Object?> remote, {DateTime? since}) async {
    if (uid.isEmpty) return;
    _uses.used(uid);
    await _loads.keep(uid, remote, since: since);
  }

  /// [uid] is signed in; another uid kept is logged out first.
  void login(String uid) {
    if (_me.isNotEmpty && uid != _me) logout();
    _me = uid;
  }

  /// Nothing is listened to or read any more; the cache stays.
  void logout() {
    _me = '';
    for (final watched in _watched.values) {
      watched.close();
    }
    _watched.clear();
    _retries.stop();
  }

  /// Not used any more (tests, a reset).
  void dispose() {
    logout();
    _uses.dispose();
    _instance = null;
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
    await _loads.running(uid);

    final watched = _watched[uid];
    if (watched == null || watched.screens == 0) return;
    // Offline no time comes, so the view isn't left waiting for one.
    if (!_config.online()) return watched.missed();
    if (!watched.heard) return;
    // The cache itself, as keep may have filled it since: then it is what shows.
    final cache = _copies.read(uid);
    if (ProfileCopies.isLatest(cache, watched.time)) {
      if (cache != null && cache[ProfileCopyKeys.time] != watched.copy?[ProfileCopyKeys.time]) watched.update(cache, _copies.givenOf(cache));
      return;
    }
    if (!_retries.allows(uid, watched.time)) return watched.missed();

    if (await _loads.load(uid, watched.time) == null) watched.missed();
  }

  // Not a finally: one that asks no server ends before putIfAbsent has kept it.
  Future<Map<String, Object?>?> _confirmOnce(String uid, {required bool latest}) => _confirming.putIfAbsent(
    '$uid/$latest',
    () => _confirm(uid, latest: latest).whenComplete(() {
      _confirming.remove('$uid/$latest');
    }),
  );

  /// [latest]: false is get's load with no cache, whose failure, the time's read included, goes to trying again.
  Future<Map<String, Object?>?> _confirm(String uid, {required bool latest}) async {
    final Object? time;
    try {
      final watched = _watched[uid];
      time = watched != null && watched.heard ? watched.time : await _config.remote.time(uid);
    } on Object {
      if (!latest) _retries.failed(uid, null, () => unawaited(get(uid, latest: false)));
      return _copies.read(uid);
    }

    final copy = _copies.read(uid);
    if (ProfileCopies.isLatest(copy, time)) return copy;

    final loaded = await _loads.load(uid, time);
    return loaded ?? _copies.read(uid);
  }
}
