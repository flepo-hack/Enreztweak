# Compatibility

## Root managers

| Manager | Status | Notes |
|---|---|---|
| Magisk 20.4+ | Supported | Action button, `action.sh`, `post-fs-data.sh`, `service.sh`, `uninstall.sh`. Action opens the local WebUI in an external browser; `ET_ACTION_TUI=1` uses the terminal menu. |
| KernelSU | Supported | Action button and native WebUI (`webroot/index.html`). |
| APatch | Supported | Magisk-compatible module format and lifecycle scripts. |
| WebUI X / MMRL | Supported | Loads `webroot/` through the manager. |
| KSU WebUI Standalone | Supported | `action.sh` tries to launch it first. |

## Android versions

- Minimum: Android 8.0 (API 26), because of the font/emoji stack and `cmd`.
- Tested logic targets Android 12–16 APIs. Newer QPRs may move vendor nodes.

## SoCs

| Family | CPU | GPU | Status |
|---|---|---|---|
| Qualcomm Snapdragon | `cpufreq/policy*` | `kgsl-3d0` (Adreno) | Primary target |
| MediaTek | `cpufreq/policy*`, `/proc/ppm` | `/proc/gpufreq*`, Mali sysfs | Supported, guarded |
| Samsung Exynos | `cpufreq/policy*` | `/sys/kernel/gpu`, Mali | Best effort |
| Google Tensor | `cpufreq/policy*` | Mali | Best effort |
| Unisoc | `cpufreq/policy*` | Mali / devfreq | Best effort |
| Tegra | `cpufreq` | `/sys/kernel/tegra_gpu` | Best effort |

The module discovers nodes at runtime. It does not assume a path exists. If a
vendor hides `cpufreq` or blocks writes, the CPU/GPU tabs report fewer nodes and
the module still handles RAM, battery and debloat.

## ROMs

### OxygenOS / ColorOS / Realme UI (primary)

- Debloat catalog: `config/debloat-oneplus.txt`.
- Telemetry packages are marked safe; gallery, file manager, cast and account
  packages are caution; SOS, launcher, keyguard, telephony and IME are never.
- The current launcher and IME are protected dynamically even if the catalog is
  wrong.

### OnePlus Nord CE 3 Lite 5G

Models: CPH2467 and CPH2465. SoC: Snapdragon 695 5G (SM6375), Adreno 619, 8 GB
RAM, 6.72" IPS LCD at 120 Hz, 5000 mAh, Android 13/14 with OxygenOS 13/14.

The module selects the `oneplus-nord-ce3-lite` profile from
`ro.product.model` or the SM6375 SoC string and adds:

- `config/devices/oneplus-nord-ce3-lite.conf` metadata.
- A 120 Hz ceiling for the display helper.
- A warning that "OLED-like" is dark/night/reduced-white, not true OLED black,
  because the panel is IPS LCD.
- `et device` and `et device-check` output for this model.

Run on the phone from **Magisk → EnreZ Tweaks → Action → 18) Device
compatibility check**. The report is also under **Action → 12) Compatibility
report**.

`device-check` prints PASS/FAIL/WARN for root, profile, cpufreq, GPU nodes,
settings, package manager, battery, thermal, island overlay and island
notification listener.

**Hardware verification status:** this repository was built and tested in a
Linux container without a physical Nord CE 3 Lite. The profile, display helper,
island installer and shell paths are covered by offline tests with fake Android
sysfs and mocked commands. The APK is compiled and signed, but overlay
behaviour, OxygenOS background killing and real battery current must be
confirmed on the phone. `et device-check` is the on-device acceptance test.

### AOSP / Pixel

- Debloat catalog: `config/debloat-aosp.txt`.
- Google Play services, Play Store, permission controller, setup wizard and
  SystemUI are never-touch.
- Font overlay usually works because AOSP uses `Roboto-*`.

### Samsung One UI

- Debloat catalog: `config/debloat-samsung.txt`.
- Samsung uses `SamsungOneUI` / `SEC` fonts. The font overlay targets whatever
  `fonts.xml` declares for `sans-serif`, so it usually works, but some themes
  bypass it.

### Xiaomi MIUI / HyperOS

- Debloat catalog: `config/debloat-xiaomi.txt`.
- Security Center and MIUI Home are never-touch.
- HyperOS may restore disabled system apps after an OTA. Re-run
  `et debloat apply safe` after updates.

### Custom ROMs

- Node discovery is the same. Custom kernels often expose extra governors
  (`sched_pixel`, `walt`, `sugov_ext`). The module prefers those.
- If the ROM ships a custom font engine (e.g. a theme picker), the overlay may
  be ignored. That is not a bug you can fix from sysfs.

## Display tuning

Three modes, all reversible:

- `et display oled on|off`: dark UI, 3400 K night light, reduced bright colours,
  0.5x animations, 120 Hz peak / 60 Hz minimum.
- `et display auto on|off`: adaptive night mode, 120 Hz peak / 60 Hz minimum,
  auto brightness, 1x animations.
- `et display custom`: interactive wizard for peak/min Hz, night mode,
  temperature, animations, brightness and colour.

Fine-grained commands:

```sh
et display set peak 60|90|120|auto
et display set min 60|90|120|auto
et display set night on|off|auto
et display set temp 2200-6500|auto
et display set anim on|off|fast
et display set brightness 0-100|auto
et display set color vivid|natural|srgb|auto
et display color vivid|natural|srgb|auto
et display temp 3400
et display restore
```

Colour mode names are mapped to vendor settings `display_color_mode` and
`screen_color_mode`; some ROMs ignore them. On an LCD panel OLED-like is a
comfort and battery mode, not true black. Every changed key is snapshotted and
`et display restore` reverts it.

## Dynamic Island

**Action → 10) Dynamic Island → 1) Install / repair** installs the bundled
`EnreZIsland.apk` (package `com.enrez.island`) and grants overlay, notification-listener, battery and
standby permissions. It is not downloaded. The overlay is Apple-like: 124x36 dp
black pill with camera dot, spring expansion to a 372x78 dp card, album art,
notification and music progress, charging progress and a profile-coloured
camera ring. It is independent Android code, not Apple's implementation.

Start, stop, open, status, uninstall and the optional SmartIsland fallback are
all in the same Action submenu. Uninstalling the module removes the island app
and its listener entry. Tap the pill, then **Iris**, to open the assistant from
the island.

## Iris and DeepSeek

Iris is on-demand only. The default provider is `deepseek-local` via Ollama
(`deepseek-r1:1.5b`), which needs no key and has no token quota. `deepseek` uses
the official DeepSeek API with a key. Other providers remain available. A local
model's real limit is phone RAM and speed; a 1.5B model is the safe starting
point for 8 GB devices.

## Updates

The module publishes `update.json` as a GitHub release asset and sets
`updateJson` to the stable `releases/latest/download/update.json` URL. Magisk,
KernelSU and APatch can use it directly. The in-module checker uses the same
metadata, verifies SHA-256 when present, and can install with
`magisk --install-module`, `ksud module install` or `apd module install`.
Auto-check runs once a day after boot; auto-install is opt-in.

## Known conflicts

The report lists modules whose id or name matches:

`encore`, `fde`, `thermal`, `perf`, `governor`, `tweak`.

Run **one** performance module at a time. Two modules writing the same
`scaling_max_freq` will fight, and the last writer wins. The module does not
disable another author's module automatically.

## Quick verification

Use the Magisk Action menu:

- **12) Compatibility report**
- **18) Device compatibility check**
- **14) Self-test**
- **17) Tweaks & status**

Expected on a supported device:

- `Verdict: READY`
- at least one CPU cluster
- at least one GPU node
- thermal zones with sane temperatures
- `package mgr : yes`, `settings : yes`

## Not supported

- Devices without root.
- Kernels that expose no `cpufreq` interface at all (rare; some heavily locked
  vendor kernels).
- Emulator images and x86 Android, unless the same sysfs nodes exist.
- Apple's `sbix` emoji font **directly**. Android cannot render `sbix`; use
  `tools/convert-apple-emoji.sh` on a PC first, then `et emoji apple <path>`.
  See [APPLE.md](APPLE.md).
