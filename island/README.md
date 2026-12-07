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
- Iris: tap the expanded pill's **Iris** button. `IrisActivity` runs one
  `/data/adb/modules/enreztweak/bin/iris ask ...` command through `su` and exits.
  It is not a service and holds no key.

## Build

```sh
../tools/build-island.sh
```

The script needs JDK 17+ and Android SDK platform 34 + build-tools 34.0.0. It
creates `island/debug.keystore` (standard debug key, password `android`) on the
first build and reuses it afterwards. The resulting APK is copied to
`module/assets/apk/EnreZIsland.apk`.

## Runtime

The module installs it from **Magisk → EnreZ Tweaks → Action → 10) Dynamic
Island → 1) Install / repair**, grants overlay and notification access, and
starts `IslandService` with an explicit `com.enrez.island.START` action. The
same Action submenu starts, stops, opens and uninstalls it.

The service is intentionally small: a single overlay view, a notification
listener, a media-session query, a battery receiver, and a 2 s music / 5 s
status refresh. It has no daemon, no analytics and no network code.
