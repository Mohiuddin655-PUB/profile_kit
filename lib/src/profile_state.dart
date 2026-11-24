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

/// What ProfileBuilder builds with, one of four; a switch over it covers every case.
sealed class ProfileState<T> {
  const ProfileState();
}

/// No profile had yet, and no look has failed: a placeholder keeps moving.
final class ProfileWaiting<T> extends ProfileState<T> {
  /// Nothing had yet.
  const ProfileWaiting();
}

/// No profile had, and the last look failed for [failure]: a placeholder stops moving.
final class ProfileMissing<T> extends ProfileState<T> {
  /// Nothing had, for [failure].
  const ProfileMissing(this.failure);

  /// Why the last look had none.
  final ProfileFailure failure;
}

/// Their [profile]; [failure] when the last look failed and this is the one kept.
final class ProfileShown<T> extends ProfileState<T> {
  /// Their profile.
  const ProfileShown(this.profile, {this.failure});

  /// What shows.
  final T profile;

  /// Why the last look had no newer one; null when it didn't fail.
  final ProfileFailure? failure;
}

/// They have no profile: an item showing them is left out.
final class ProfileNone<T> extends ProfileState<T> {
  /// They have none.
  const ProfileNone();
}
