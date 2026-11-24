/// The fields of what the package keeps in the cache; the same names apps kept before, so older copies still read.
abstract final class ProfileCopyKeys {
  /// The backend's time a copy or retry is of.
  static const time = 'time';

  /// A copy's profile, as JSON.
  static const values = 'values';

  /// A retry's failed tries so far.
  static const tries = 'tries';

  /// A retry's next slot (ms).
  static const next = 'next';

  /// A retry's update is done: loaded, or out of slots.
  static const loaded = 'loaded';

  /// The uses list's uids, oldest first.
  static const ids = 'ids';
}

/// The cache keys ProfileConfig uses unless the app gives its own.
abstract final class ProfileStoreKeys {
  /// Followed by a uid: that person's copy.
  static const copyPrefix = 'public_profile_';

  /// Followed by a uid: that person's retry.
  static const retryPrefix = 'profile_retry_';

  /// Who was used, oldest first.
  static const uses = 'profile_uses';
}
