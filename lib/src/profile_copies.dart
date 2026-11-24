import '../keys/profile_copy_keys.dart';
import 'profile_config.dart';
import 'profile_state.dart';

/// Each person's profile as the cache keeps it: `{time, values}`.
class ProfileCopies<T> {
  /// Kept with [_config]'s cache and key.
  ProfileCopies(this._config);

  final ProfileConfig<T> _config;

  /// [uid]'s copy's key.
  String keyOf(String uid) => '${_config.copyKeyPrefix}$uid';

  /// [uid]'s copy; null when none is kept.
  Map<String, Object?>? read(String uid) => _config.store.read(keyOf(uid));

  /// [copy] kept as [uid]'s; false when the phone couldn't keep it.
  Future<bool> write(String uid, Map<String, Object?> copy) => _config.store.write(keyOf(uid), copy);

  /// [copy] is there and as new as [time], the backend's: no change marked after it was kept. With no time, nothing
  /// was ever marked; a copy kept without a time is older than any.
  static bool isLatest(Map<String, Object?>? copy, Object? time) {
    if (copy == null) return false;
    if (time is! num) return true;
    final kept = copy[ProfileCopyKeys.time];
    return kept is num && kept >= time;
  }

  /// [copy] as PublicProfiles gives it: an empty profile when the person has none; null when there is no copy.
  T? givenOf(Map<String, Object?>? copy) {
    if (copy == null) return null;
    final values = copy[ProfileCopyKeys.values];
    return _config.decode(values is Map ? Map<String, Object?>.from(values) : null);
  }

  /// [copy] as ProfileBuilder shows it; [failure], the last look's, only matters with no copy.
  ProfileState<T> stateOf(Map<String, Object?>? copy, ProfileFailure? failure) {
    if (copy == null) return failure == null ? ProfileWaiting<T>() : ProfileMissing<T>(failure);
    final values = copy[ProfileCopyKeys.values];
    if (values is! Map) return ProfileNone<T>();
    return ProfileShown<T>(_config.decode(Map<String, Object?>.from(values)));
  }

  /// [remote] as JSON can keep it; null stays null (no profile).
  Map<String, Object?>? valuesOf(Map<String, Object?>? remote) => remote == null ? null : _config.remote.plain(remote);
}
