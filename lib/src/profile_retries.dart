import 'dart:async' show Timer;

import '../keys/profile_copy_keys.dart';
import 'profile_config.dart';

/// Trying again (flowcharts/public_profiles, App: trying again): only the first failure of an update starts a timer
/// (firstRetry) and saves no slot, so if the app closes first, the next time on screen tries it at once; after that, an
/// update is tried again only when it is on screen and its next slot (retrySlots) has come. Out of slots, or loaded,
/// the update is marked loaded; a new update starts again. Kept in the cache, one for each person.
class ProfileRetries {
  /// [_active]: someone is signed in; signed out, nothing is tried any more.
  ProfileRetries(this._config, this._active);

  final ProfileConfig<Object?> _config;
  final bool Function() _active;
  final _timers = <String, Timer>{};

  /// [uid]'s retry's key.
  String keyOf(String uid) => '${_config.retryKeyPrefix}$uid';

  Map<String, Object?>? _read(String key) => _config.store.read(key);

  void _write(String key, Map<String, Object?> retry) => _config.store.write(key, retry).ignore();

  /// [time] can be read now on screen: a new update, or one that failed with a slot left and reached.
  bool allows(String uid, Object? time) {
    final retry = _read(keyOf(uid));
    if (retry == null || !_same(retry, time)) return true;
    if (retry[ProfileCopyKeys.loaded] == true) return false;
    final next = retry[ProfileCopyKeys.next];
    return next is! int || DateTime.now().millisecondsSinceEpoch >= next;
  }

  /// A load of [time] failed: the first failure is saved with no slot, waits firstRetry and [load]s again; a later one
  /// saves the next slot, or marks the update loaded when none is left.
  void failed(String uid, Object? time, void Function() load) {
    if (!_active()) return;
    final key = keyOf(uid);
    final retry = _read(key);
    final before = retry != null && _same(retry, time) ? retry[ProfileCopyKeys.tries] : null;
    final tries = (before is int ? before : 0) + 1;
    final slots = _config.retrySlots;

    if (tries == 1) {
      _write(key, {ProfileCopyKeys.time: time, ProfileCopyKeys.tries: tries});
      _timers[uid]?.cancel();
      _timers[uid] = Timer(_config.firstRetry, () {
        _timers.remove(uid);
        if (_active()) load();
      });
      return;
    }
    if (tries - 1 > slots.length) {
      _write(key, {ProfileCopyKeys.time: time, ProfileCopyKeys.loaded: true});
      return;
    }
    final next = DateTime.now().add(slots[tries - 2]).millisecondsSinceEpoch;
    _write(key, {ProfileCopyKeys.time: time, ProfileCopyKeys.tries: tries, ProfileCopyKeys.next: next});
  }

  /// [time] was loaded: this update is done.
  void loaded(String uid, Object? time) {
    final key = keyOf(uid);
    if (_read(key) == null) return;
    _timers.remove(uid)?.cancel();
    _write(key, {ProfileCopyKeys.time: time, ProfileCopyKeys.loaded: true});
  }

  /// Signed out: no timer runs any more; what was saved stays.
  void stop() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
  }

  /// The same update: its time, or one that failed before its time was known (the backend not answering).
  static bool _same(Map<String, Object?> retry, Object? time) {
    final kept = retry[ProfileCopyKeys.time];
    return kept == time || (kept == null && retry[ProfileCopyKeys.loaded] != true);
  }
}
