# profile_kit

Others' profiles for any app and any backend.

- Each profile is kept in the cache with the backend's time it was read at, and read again only when that time is
  newer: the backend keeps a small time for each person (a config database) next to the profile (a main database).
- One shared listener of the time for each person on screen; closed `unwatchGrace` after the last screen leaves.
  On screen means with the app in front: in the background each listener stops after `unwatchGrace`, and back in
  front each view still open is listened to and looked at again, with nothing for the view to do.
- `get(latest: true)` checks the time first and gives the cache after `confirmWait` at most; `latest: false` gives the
  cache as it is.
- A failed read is tried again after `firstRetry`, then only on screen at each of `retrySlots`.
- At most `limit` people in the cache, the least recently used dropped first, never someone on screen.
- `ProfileBuilder` watches by itself: only while over half of it is on screen when `visibleOnly` (the default), else while
  it is in the tree.

```dart
PublicProfiles.init(ProfileConfig<MyProfile>(
  remote: myRemote, store: myStore, decode: MyProfile.fromValues, online: () => network.online,
));
final profiles = PublicProfiles.of<MyProfile>();
profiles.login(uid);                       // signed in
profiles.logout();                         // signed out

ProfileBuilder<MyProfile>(uid: uid, builder: (context, profile, child) => ...);   // auto
final p = profiles.watch(uid); /* ... */ profiles.unwatch(uid);                   // manual
await profiles.get(uid);                   // once
```

The flow: docs/anom/architectures/{flowcharts,algorithms,schemas}/public_profiles.
