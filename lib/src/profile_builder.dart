import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:visibility_detector/visibility_detector.dart';

import 'profile_state.dart';
import 'public_profiles.dart';

/// Builds with [uid]'s profile (auto): watches them while over half of it is on screen ([visibleOnly]) or while in the
/// tree, with the app in front; unwatches as it leaves, and rebuilds only itself when the profile changes. Not watched
/// yet, it shows the cache's copy. [profile] is null while there is none, an empty one when they have none. [T]: the
/// type PublicProfiles.init was given.
class ProfileBuilder<T> extends StatefulWidget {
  /// See each field.
  const ProfileBuilder({super.key, required this.uid, required this.builder, this.same, this.visibleOnly, this.child});

  /// Whose profile.
  final String uid;

  /// What it builds: their profile, and why the last look ended with none had; [child] is passed through, built once.
  final Widget Function(BuildContext context, ProfileState<T> state, Widget? child) builder;

  /// A new profile that shows the same as the one before (only what this builds from): no rebuild. None: every
  /// new one rebuilds.
  final bool Function(T before, T after)? same;

  /// Watches only while over half of it is on screen; null: the config's visibleOnly.
  final bool? visibleOnly;

  /// A part that doesn't depend on the profile.
  final Widget? child;

  @override
  State<ProfileBuilder<T>> createState() => _ProfileBuilderState<T>();
}

class _ProfileBuilderState<T> extends State<ProfileBuilder<T>> {
  /// Seen when over half of it is on screen.
  static const _seenFraction = 0.5;

  ValueListenable<T?>? _live;
  ValueListenable<ProfileFailure?>? _failureLive;
  T? _profile;
  ProfileFailure? _failure;

  /// The uid watched now; null while not watching.
  String? _watching;
  bool _visible = false;

  /// Keeps the detector apart from another builder of the same uid.
  late final _key = UniqueKey();

  final _profiles = PublicProfiles.of<T>();

  bool get _visibleOnly => widget.visibleOnly ?? _profiles.visibleOnly;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(ProfileBuilder<T> old) {
    super.didUpdateWidget(old);
    if (old.uid == widget.uid && old.visibleOnly == widget.visibleOnly) return;
    _stop();
    _sync();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  /// Watches when it should now, else shows the cache's copy.
  void _sync() {
    if (_visibleOnly && !_visible) {
      _profile = _profiles.cached(widget.uid);
      _failure = null;
      return;
    }
    if (_watching == widget.uid) return;
    _watching = widget.uid;
    final live = _live = _profiles.watch(widget.uid)..addListener(_changed);
    final failure = _failureLive = _profiles.failureOf(widget.uid)..addListener(_failureChanged);
    _profile = live.value ?? _profile;
    _failure = failure.value;
  }

  void _stop() {
    final watching = _watching;
    if (watching == null) return;
    _live?.removeListener(_changed);
    _failureLive?.removeListener(_failureChanged);
    _live = null;
    _failureLive = null;
    _watching = null;
    _profiles.unwatch(watching);
  }

  void _changed() {
    final after = _live?.value;
    final before = _profile;
    if (after == null || identical(after, before)) return;
    _profile = after;
    final same = widget.same;
    if (before != null && same != null && same(before, after)) return;
    setState(() {});
  }

  void _failureChanged() {
    final failure = _failureLive?.value;
    if (failure != _failure) setState(() => _failure = failure);
  }

  void _visibilityChanged(VisibilityInfo info) {
    // The detector may still tell after dispose.
    if (!mounted) return;
    final visible = info.visibleFraction > _seenFraction;
    if (visible == _visible) return;
    _visible = visible;
    if (!visible) _stop();
    setState(_sync);
  }

  @override
  Widget build(BuildContext context) {
    final built = widget.builder(context, ProfileState(profile: _profile, failure: _failure), widget.child);
    if (!_visibleOnly) return built;
    return VisibilityDetector(key: _key, onVisibilityChanged: _visibilityChanged, child: built);
  }
}
