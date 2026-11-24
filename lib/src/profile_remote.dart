/// The app's backend for profiles: a time for each person that changes with their profile (a config database: CDB,
/// Redis, a socket server), and the profile itself (a main database: MDB, SQL, HTTP). Each call sets its own timeout.
abstract interface class ProfileRemote {
  /// [uid]'s time now; null when none was ever marked.
  Future<Object?> time(String uid);

  /// [uid]'s time, and each time it changes.
  Stream<Object?> times(String uid);

  /// [uid]'s profile, from the server, not a cache; null when they have none.
  Future<Map<String, Object?>?> read(String uid);

  /// [values] as JSON can keep them (a timestamp as a number).
  Map<String, Object?> plain(Map<String, Object?> values);

  /// When [values] was last changed (ms), as [read] or [plain] gave it; null when it doesn't say.
  int? updatedAtOf(Map<String, Object?> values);

  /// [error] only means the server couldn't be reached (offline, a timeout): no error to record.
  bool unreachable(Object error);
}
