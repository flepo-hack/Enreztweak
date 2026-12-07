# EnreZ Island

A small Android overlay app used by the EnreZ Tweaks module. It is built from
this source tree and bundled as `module/assets/apk/EnreZIsland.apk`.

The UI is Apple-like: a 124x36 dp black pill with a camera dot, a spring
expansion to a 372x78 dp card, album art, notification/music progress bars,
charging progress and a profile-coloured camera ring. It is independent Android
code, not Apple's implementation.

- Package: `com.enrez.island`
- minSdk 26, targetSdk 34
- Permissions: overlay, foreground service (special use), notifications,
  boot completed, notification listener. No network permission.
- Status source: `status` file in the app's external files directory, written by
  the module, with `/data/local/tmp/enreztweak_public` as a fallback.

## Build

```sh
../tools/build-island.sh
```

The script needs JDK 17+ and Android SDK platform 34 + build-tools 34.0.0. It
creates `island/debug.keystore` (standard debug key, password `android`) on the
first build and reuses it afterwards. The resulting APK is copied to
`module/assets/apk/EnreZIsland.apk`.

## Runtime

The module installs it with `pm install -r -g`, grants overlay and notification
access, and starts `IslandService` with an explicit `com.enrez.island.START`
action. `et island stop` stops the service; `et island uninstall` removes the
app and its listener entry.

The service is intentionally small: a single overlay view, a notification
listener, a media-session query, a battery receiver, and a 2 s music / 5 s
status refresh. It has no daemon, no analytics and no network code.
