import 'profile_store.dart';

/// A cache kept in memory, for demos and debug builds: gone when the app closes.
class MemoryProfileStore implements ProfileStore {
  final _copies = <String, Map<String, Object?>>{};

  @override
  Map<String, Object?>? read(String key) => _copies[key];

  @override
  Future<bool> write(String key, Map<String, Object?> copy) async {
    _copies[key] = {...copy};
    return true;
  }

  @override
  Future<void> remove(String key) async => _copies.remove(key);

  @override
  Iterable<String> get keys => _copies.keys;
}
