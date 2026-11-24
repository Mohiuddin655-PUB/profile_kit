/// The app's cache on the phone: JSON maps under keys (shared preferences, a file, a database).
abstract interface class ProfileStore {
  /// The map under [key]; null when there is none or it can't be read.
  Map<String, Object?>? read(String key);

  /// [copy] kept under [key]; false when the phone couldn't keep it.
  Future<bool> write(String key, Map<String, Object?> copy);

  /// The map under [key] let go.
  Future<void> remove(String key);

  /// Every key kept now, the app's others too.
  Iterable<String> get keys;
}
