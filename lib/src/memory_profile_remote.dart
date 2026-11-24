import 'dart:async' show StreamController;

import 'profile_remote.dart';

/// A backend kept in memory, for demos and debug builds: each person's profile and time, and who refuses reads.
class MemoryProfileRemote implements ProfileRemote {
  final _profiles = <String, Map<String, Object?>>{};
  final _times = <String, int>{};
  final _changes = StreamController<String>.broadcast();

  /// People whose reads fail as refused.
  final refused = <String>{};

  /// [uid]'s profile set as another phone would, with a new time; null removes it.
  void put(String uid, Map<String, Object?>? values) {
    values == null ? _profiles.remove(uid) : _profiles[uid] = {...values};
    _times[uid] = DateTime.now().millisecondsSinceEpoch;
    _changes.add(uid);
  }

  /// Not used any more.
  Future<void> dispose() => _changes.close();

  @override
  Future<Object?> time(String uid) async => _times[uid];

  @override
  Stream<Object?> times(String uid) async* {
    yield _times[uid];
    yield* _changes.stream.where((changed) => changed == uid).map((_) => _times[uid]);
  }

  @override
  Future<Map<String, Object?>?> read(String uid) async {
    if (refused.contains(uid)) throw StateError('refused');
    final values = _profiles[uid];
    return values == null ? null : {...values};
  }

  @override
  Map<String, Object?> plain(Map<String, Object?> values) => values;

  @override
  int? updatedAtOf(Map<String, Object?> values) => null;

  @override
  bool unreachable(Object error) => false;
}
