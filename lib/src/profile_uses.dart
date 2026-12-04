import 'dart:async' show Timer, unawaited;
import 'dart:collection' show LinkedHashSet;

import 'package:flutter/widgets.dart' show AppLifecycleListener;

import '../keys/profile_copy_keys.dart';
import 'profile_config.dart';

/// The cache's limit: at most limit people, the least recently
/// used dropped first with their retry, checked when the list is saved (by then the rows a list just showed are
/// watched); someone watched is never dropped.
class ProfileUses {
  /// [_watched]: whether someone is on screen now; [_retryKeyOf]: their retry's key.
  ProfileUses(this._config, this._watched, this._retryKeyOf);

  final ProfileConfig<Object?> _config;
  final bool Function(String uid) _watched;
  final String Function(String uid) _retryKeyOf;

  /// Oldest used first.
  LinkedHashSet<String>? _order;
  Timer? _save;
  AppLifecycleListener? _lifecycle;

  /// [uid]'s copy was got, watched, loaded or kept.
  void used(String uid) {
    final order = _order ??= _open();
    order.remove(uid);
    order.add(uid);
    _save ??= Timer(_config.usesSaveAfter, _saveNow);
  }

  /// The kept list; none yet: one made from the copies kept, all as the oldest.
  LinkedHashSet<String> _open() {
    _lifecycle = AppLifecycleListener(onHide: _saveNow);
    final ids = _config.store.read(_config.usesKey)?[ProfileCopyKeys.ids];
    if (ids is List) return LinkedHashSet.of(ids.whereType<String>());
    final prefix = _config.copyKeyPrefix;
    return LinkedHashSet.of([
      for (final key in _config.store.keys)
        if (key.startsWith(prefix)) key.substring(prefix.length),
    ]);
  }

  void _drop(LinkedHashSet<String> order) {
    while (order.length > _config.limit) {
      final oldest = order.where((uid) => !_watched(uid)).firstOrNull;
      if (oldest == null) return;
      order.remove(oldest);
      unawaited(_config.store.remove('${_config.copyKeyPrefix}$oldest'));
      unawaited(_config.store.remove(_retryKeyOf(oldest)));
    }
  }

  void _saveNow() {
    _save?.cancel();
    _save = null;
    final order = _order;
    if (order == null) return;
    _drop(order);
    unawaited(_config.store.write(_config.usesKey, {ProfileCopyKeys.ids: order.toList()}));
  }

  /// [uid] forgotten: off the list, their copy and retry gone.
  Future<void> forget(String uid) async {
    final order = _order ??= _open();
    if (order.remove(uid)) _save ??= Timer(_config.usesSaveAfter, _saveNow);
    await _config.store.remove('${_config.copyKeyPrefix}$uid');
    await _config.store.remove(_retryKeyOf(uid));
  }

  /// Not used any more (tests, a reset): nothing is saved later.
  void dispose() {
    _save?.cancel();
    _lifecycle?.dispose();
  }
}
