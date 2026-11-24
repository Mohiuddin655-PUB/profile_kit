/// Where a failure happened, as told to ProfileConfig.onError.
abstract final class ProfileErrors {
  /// A profile's read.
  static const load = 'public profile load';

  /// The listener of a watched profile's time.
  static const listen = 'public profile listen';

  /// A profile the cache couldn't keep; told once an app run.
  static const save = 'public profile save';
}
