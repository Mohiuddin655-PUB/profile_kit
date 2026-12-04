import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;

import 'profile_config.dart';
import 'profile_copies.dart';
import 'profile_loads.dart';
import 'profile_retries.dart';
import 'profile_state.dart';
import 'profile_uses.dart';
import 'profile_watches.dart';

/// Others' profiles: each kept in the cache with the backend's time it was
/// read at, and read again only when that time is newer than the cache's. [init] once, then [i] or [of].
class PublicProfiles<T> {
  PublicProfiles._(this._config);

  static PublicProfiles<Object?>? _instance;

  /// [init] was called: a background engine that may start it again asks first.
  static bool get started => _instance != null;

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
  late final ProfileUses _uses = ProfileUses(_config, (uid) => _watches.has(uid), _retries.keyOf);
  late final ProfileLoads<T> _loads = ProfileLoads<T>(_config, _copies, _retries, _uses, (uid, copy) => _watches.show(uid, copy));
  late final ProfileWatches<T> _watches = ProfileWatches<T>(_config, _copies, _retries, () => _loads);

  /// One confirm a person at a time for each kind of get: latest, and not.
  final _confirming = <String, Future<Map<String, Object?>?>>{};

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

  /// [uid] is on screen, with the app in front: their profile, changing as it changes. Each watch needs its [unwatch]
  /// (ProfileBuilder does both); the app's background and front are handled here.
  ValueListenable<T?> watch(String uid) {
    if (uid.isEmpty) return ValueNotifier(null);
    _uses.used(uid);
    return _watches.watch(uid);
  }

  /// [uid] left a screen; once for each [watch]. The listener closes unwatchGrace after the last.
  void unwatch(String uid) => _watches.unwatch(uid);

  /// [uid]'s profile and the last look's failure, as ProfileBuilder shows them; the cache's while not watched.
  ValueListenable<ProfileState<T>> stateOf(String uid) => _watches.stateOf(uid);

  /// [uid]'s cache as ProfileBuilder shows it, nothing asked.
  ProfileState<T> cachedState(String uid) => _copies.stateOf(_copies.read(uid), null);

  /// Why the last look at [uid] on screen ended with no profile had; null when it didn't or they aren't watched.
  ValueListenable<ProfileFailure?> failureOf(String uid) => _watches.failureOf(uid);

  /// [remote], a profile another read brought (a liked card), kept so it isn't read again. [since]: when that read
  /// started, by the server's clock; kept as its time, with no read of the backend's time.
  Future<void> keep(String uid, Map<String, Object?> remote, {DateTime? since}) async {
    if (uid.isEmpty) return;
    _uses.used(uid);
    await _loads.keep(uid, remote, since: since);
  }

  /// [uid] forgotten, as if never met: their copy, retry and place in the cache's limit gone; a later get reads them
  /// from the backend again.
  Future<void> forget(String uid) async {
    if (uid.isNotEmpty) await _uses.forget(uid);
  }

  /// [uid] is signed in; another uid kept is logged out first.
  void login(String uid) {
    if (_me.isNotEmpty && uid != _me) logout();
    _me = uid;
  }

  /// Nothing is listened to or read any more; the cache stays.
  void logout() {
    _me = '';
    _watches.stop();
    _retries.stop();
  }

  /// Not used any more (tests, a reset).
  void dispose() {
    logout();
    _watches.dispose();
    _uses.dispose();
    _instance = null;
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
      final heard = _watches.heardOf(uid);
      time = heard != null ? heard.$1 : await _config.remote.time(uid);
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
