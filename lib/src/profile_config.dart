import '../keys/profile_copy_keys.dart';
import 'profile_remote.dart';
import 'profile_store.dart';

/// Something the package couldn't do, for the app to record: [where] is one of ProfileErrors.
typedef ProfileErrorReporter = void Function(Object error, StackTrace stack, String where);

/// What the app gives PublicProfiles: its backend, its cache, its profile type and every time the flow waits.
class ProfileConfig<T> {
  /// See each field.
  const ProfileConfig({
    required this.remote,
    required this.store,
    required this.decode,
    required this.online,
    this.copyKeyPrefix = ProfileStoreKeys.copyPrefix,
    this.retryKeyPrefix = ProfileStoreKeys.retryPrefix,
    this.usesKey = ProfileStoreKeys.uses,
    this.limit = 500,
    this.visibleOnly = true,
    this.unwatchGrace = const Duration(seconds: 8),
    this.confirmWait = const Duration(seconds: 3),
    this.sameChange = const Duration(minutes: 1),
    this.firstRetry = const Duration(seconds: 15),
    this.retrySlots = const [Duration(minutes: 15), Duration(hours: 1), Duration(days: 1)],
    this.usesSaveAfter = const Duration(seconds: 5),
    this.onError,
  });

  /// The backend: where profiles and their times are read.
  final ProfileRemote remote;

  /// The cache: where each copy, retry and the uses list are kept.
  final ProfileStore store;

  /// A kept profile's values as the app's type; null [values]: the person has none (an empty profile).
  final T Function(Map<String, Object?>? values) decode;

  /// The phone has a network now.
  final bool Function() online;

  /// Followed by a uid: that person's copy in the cache.
  final String copyKeyPrefix;

  /// Followed by a uid: that person's retry in the cache.
  final String retryKeyPrefix;

  /// The cache's list of who was used, oldest first.
  final String usesKey;

  /// The most people the cache keeps; the least recently used are dropped first, never someone on screen.
  final int limit;

  /// ProfileBuilder watches only while over half of it is on screen (a builder may say otherwise).
  final bool visibleOnly;

  /// No screen shows someone any more: their listener closes only after this, so one scrolled off and soon back keeps it.
  final Duration unwatchGrace;

  /// The longest get waits for the server when it has a cache to give instead.
  final Duration confirmWait;

  /// A time this much newer than a kept profile's updatedAt marks a change after it was read.
  final Duration sameChange;

  /// After an update's first failed read, it is read again after this.
  final Duration firstRetry;

  /// After that, the on-screen slots of each further failure, in order; out of slots, the update is left.
  final List<Duration> retrySlots;

  /// The uses list is saved at most this often, and at once when the app goes to the background.
  final Duration usesSaveAfter;

  /// Told of each failure the flow carries on from, unless the server just couldn't be reached.
  final ProfileErrorReporter? onError;
}
