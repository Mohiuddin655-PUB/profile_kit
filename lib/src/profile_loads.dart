import 'dart:async' show unawaited;

import '../error_codes/profile_errors.dart';
import '../keys/profile_copy_keys.dart';
import 'profile_config.dart';
import 'profile_copies.dart';
import 'profile_retries.dart';
import 'profile_state.dart';
import 'profile_uses.dart';

/// A load: one read of a person at a time, saved to the cache with the time
/// had before it; a failed read is handed to [ProfileRetries], a failed save told once an app run.
class ProfileLoads<T> {
  /// [_show]: the new copy, for whoever watches that person.
  ProfileLoads(this._config, this._copies, this._retries, this._uses, this._show);

  final ProfileConfig<T> _config;
  final ProfileCopies<T> _copies;
  final ProfileRetries _retries;
  final ProfileUses _uses;
  final void Function(String uid, Map<String, Object?> copy) _show;

  final _loading = <String, Future<Map<String, Object?>?>>{};

  /// Whose last read was refused or broke (not the phone's problem: the net, a timeout).
  final _refused = <String>{};

  /// Why each person's last load gave null, until one comes.
  final _failures = <String, ProfileFailure>{};

  /// One failed save is enough to know of it: a phone that can't keep them fails each time.
  bool _saveFailTold = false;

  /// [uid]'s profile read with [time], the backend's time had before; the new copy, or null when it wasn't had or kept.
  /// Asked again while one runs: that one is waited for.
  Future<Map<String, Object?>?> load(String uid, Object? time) => _loading.putIfAbsent(
    uid,
    // Not a finally: one that asks no server ends before putIfAbsent has kept it.
    () => _load(uid, time).whenComplete(() {
      _loading.remove(uid);
    }),
  );

  /// [remote] kept as PublicProfiles.keep says: with [since] as its time; else with the backend's time, or loaded when
  /// that is newer than [remote]'s own updatedAt.
  Future<void> keep(String uid, Map<String, Object?> remote, {DateTime? since}) async {
    final values = _copies.valuesOf(remote);

    if (since != null) {
      await _copies.write(uid, {ProfileCopyKeys.time: since.millisecondsSinceEpoch, ProfileCopyKeys.values: values});
      return;
    }

    final Object? time;
    try {
      time = await _config.remote.time(uid);
    } on Object {
      // No time: read once when next needed.
      await _copies.write(uid, {ProfileCopyKeys.values: values});
      return;
    }

    final updatedAt = _config.remote.updatedAtOf(remote);
    // No updatedAt to tell by: loaded, as a change after that read can't be ruled out.
    if (time is num && (updatedAt == null || time > updatedAt + _config.sameChange.inMilliseconds)) {
      await load(uid, time);
      return;
    }
    await _copies.write(uid, {ProfileCopyKeys.time: time, ProfileCopyKeys.values: values});
  }

  /// [uid]'s last read was refused or broke, rather than not reaching the server.
  bool refused(String uid) => _refused.contains(uid);

  /// Why [uid]'s last load gave null; null when it didn't.
  ProfileFailure? failureOf(String uid) => _failures[uid];

  /// Whether [uid] is loading now.
  Future<Map<String, Object?>?>? running(String uid) => _loading[uid];

  Future<Map<String, Object?>?> _load(String uid, Object? time) async {
    if (!_config.online()) return _fail(uid, ProfileFailure.offline);

    final Map<String, Object?>? remote;
    try {
      remote = await _config.remote.read(uid);
    } on Object catch (error, stack) {
      final reason = !_config.online()
          ? ProfileFailure.offline
          : _config.remote.unreachable(error)
          ? ProfileFailure.unreachable
          : ProfileFailure.refused;
      if (reason == ProfileFailure.refused) _refused.add(uid);
      failed(error, stack, ProfileErrors.load);
      _retries.failed(uid, time, () => unawaited(load(uid, time)));
      return _fail(uid, reason);
    }

    _refused.remove(uid);
    // No profile is kept too, so it isn't read again until its time changes.
    final copy = <String, Object?>{ProfileCopyKeys.time: time, ProfileCopyKeys.values: _copies.valuesOf(remote)};
    if (!await _copies.write(uid, copy)) {
      _saveFailed();
      // No new one given: it waits for its next slot like any failed load, so a phone that can't keep it doesn't read
      // it each time it is on screen.
      _retries.failed(uid, time, () => unawaited(load(uid, time)));
      return _fail(uid, ProfileFailure.notSaved);
    }
    _failures.remove(uid);
    _retries.loaded(uid, time);
    _uses.used(uid);
    _show(uid, copy);
    return copy;
  }

  Map<String, Object?>? _fail(String uid, ProfileFailure reason) {
    _failures[uid] = reason;
    return null;
  }

  /// [error] told to onError unless the server just couldn't be reached.
  void failed(Object error, StackTrace stack, String where) {
    if (_config.remote.unreachable(error) || !_config.online()) return;
    _config.onError?.call(error, stack, where);
  }

  void _saveFailed() {
    if (_saveFailTold) return;
    _saveFailTold = true;
    // No uid and no profile: only that the phone couldn't keep one.
    _config.onError?.call(StateError('public profile not saved'), StackTrace.current, ProfileErrors.save);
  }
}
