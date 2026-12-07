# EnreZ Tweaks

A single Magisk / KernelSU / APatch module for rooted Android phones:
smart CPU and GPU profiles, kernel VM tuning, reversible debloat, an
iPhone-style open font and emoji pack, a Dynamic Island installer, and a tiny
on-demand AI assistant called Iris.

No companion app is required. Everything works from the Magisk **Action**
button. A WebUI is included for KernelSU, WebUI X and MMRL.

<p align="center">
  <img src="screenshots/webui-home.png" width="300" alt="EnreZ Tweaks WebUI home">
  <img src="screenshots/webui-debloat.png" width="300" alt="EnreZ Tweaks debloat">
</p>

## What it actually does

| Area | What happens |
|---|---|
| CPU | Writes real `cpufreq` OPPs. Profiles: Performance, Smart, Balanced, Battery, Gaming, Custom. |
| GPU | Adreno (`kgsl`), Mali, MediaTek `gpufreq`, and generic `devfreq`. Same profile caps. Optional Vulkan HWUI. |
| Smart mode | Screen off / idle → 40 % + powersave. Normal app → 70 %. Game in the foreground → 100 %. |
| RAM | `vm.*` sysctls, safe `am kill-all`, `drop_caches`, `fstrim`, zram status. |
| Debloat | Curated catalogs with safe / caution / never levels. Default action is `pm disable-user` (reversible). |
| Battery | Adaptive battery, scan-off, app standby, device idle, CPU idle governor. |
| Font | Open SF-like **Inter** (SIL OFL) overlaid on the active sans-serif family. |
| Emoji | Open **Twemoji** (CC-BY 4.0). Apple's font is proprietary and is not bundled. |
| Dynamic Island | Installs **SmartIsland** (GPL-3.0) from its official GitHub release and grants its permissions. |
| Iris AI | On-demand CLI assistant with web search. No daemon, no wake lock, no bundled key. |
| Safety | Boot guard, snapshots, thermal guard, panic restore, full uninstall restore. |

## Install

Requirements:

- Android 8.0+ (API 26+), rooted with Magisk 20.4+, KernelSU, or APatch.
- An unlocked bootloader is normally required to root. This voids warranties.
- No custom kernel is required. A custom kernel can expose more OPPs.

1. Download `EnreZ-Tweaks-1.0.0.zip` from Releases.
2. Magisk → Modules → Install from storage → pick the ZIP.
3. Reboot.
4. Magisk → Modules → EnreZ Tweaks → **Action**.

On the first boot it starts in **Smart** mode. Change the profile from the
Action menu. The module does not replace system files at install time.

## Profiles

| Profile | Idle | Normal app | Game |
|---|---|---|---|
| Performance | 100 % | 100 % | 100 % |
| **Smart** (default) | 40 % + powersave | 70 % | 100 % |
| Balanced | 35 % + powersave | 70 % | 90 % |
| Battery | 30 % + powersave | 50 % | 50 % |
| Gaming | 50 % | 80 % | 100 % |
| Custom | your caps | your caps | your caps |

"Game" means the foreground package is in `config/games.txt`, in your own
`/data/adb/enreztweak/games.txt`, or ships a known game engine library
(`libunity.so`, `libil2cpp.so`, `libUE4.so`, …).

"Percent" is a percentage of the kernel's own `cpuinfo_max_freq` for each
cluster. The module picks the highest real OPP at or below that point. It never
writes a frequency outside `[cpuinfo_min_freq, cpuinfo_max_freq]`.

## Action menu

```
 1) Performance   2) Smart   3) Balanced   4) Battery   5) Gaming   6) Custom
 7) Free RAM      8) Debloat 9) Font/emoji 10) Dynamic Island 11) Iris AI
12) Report       13) Restore stock        14) Self-test
```

## WebUI

- KernelSU / WebUI X / MMRL: open the module and use the native WebUI.
- Magisk: the Action button opens the terminal menu. Item 15 starts the WebUI
  and opens it in the browser. You can also run
  `sh /data/adb/modules/enreztweak/action.sh webui`. It binds to `127.0.0.1`,
  uses a random token, and stops after 15 minutes.

## Debloat

The catalogs live in `module/config/debloat-*.txt`:

```
package|risk|category|note
```

`risk` is `safe`, `caution`, or `never`. `never` packages are refused even if
you ask for them. The current launcher and the current input method are also
protected dynamically.

Default action:

```sh
et debloat apply safe          # disable every installed safe package
et debloat apply caution       # safe + caution
et debloat pick                # choose interactively
et debloat restore all         # enable everything back
et debloat bgstop              # force-stop background bloat, no disable
```

Nothing is uninstalled by default. If you explicitly choose
`et debloat uninstall <pkg>`, it uses `pm uninstall -k --user 0`, which keeps
the APK in `/system` and the app data, and can be undone with
`cmd package install-existing --user 0 <pkg>`.

## Font and emoji

- **Inter** is bundled (SIL OFL 1.1). It is an open, SF-like typeface, not
  Apple's SF Pro.
- **Twemoji** is bundled (CC-BY 4.0 graphics, Apache-2.0 font code).
- Apple Color Emoji is proprietary and uses the `sbix` format, which Android's
  font stack cannot render. The module will accept an Android-compatible
  (CBDT/COLR) emoji file that you supply; it never downloads Apple assets.
- Font and emoji overlays are opt-in. Reboot after applying. Remove them from
  the same menu.

```sh
et font apply inter
et font apply custom /sdcard/MyFont.ttf
et font restore
et emoji twemoji
et emoji custom /sdcard/AndroidEmoji.ttf
et emoji off
```

## Dynamic Island

`et island install` downloads the official SmartIsland release, verifies its
SHA-256, installs it with `pm install`, and grants:

- display over other apps,
- notification listener access,
- background run app-op,
- battery optimisation exemption.

SmartIsland is GPL-3.0 and is **not** bundled in the ZIP. The result is an
open-source Android implementation of the island, not Apple's proprietary code.

## Iris AI

Iris is a shell script. It runs only when you call it. There is no service, no
wake lock, and no background process.

```sh
su -c /data/adb/enreztweak/iris setup
su -c /data/adb/enreztweak/iris ask "what is the weather in Helsinki?"
su -c /data/adb/enreztweak/iris chat
```

Providers: OpenAI, OpenRouter, Groq, Gemini, Ollama, and any
OpenAI-compatible endpoint.

**About "unlimited":** no hosted LLM is unlimited without a quota. Iris gives
you three honest options:

1. Your own key on a free-tier provider.
2. A paid provider, if you choose one.
3. **Ollama on the phone or LAN** — genuinely unlimited, because the model runs
   on hardware you own. It needs enough RAM for the model you pick.

Web search uses DuckDuckGo HTML by default. The model can request a search with
a single `SEARCH:` line; the script runs the search and sends the results back.

## Compatibility

See [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md). Short version:

- Primary target: OxygenOS / ColorOS / Realme UI.
- Stock AOSP and custom ROMs: best effort, based on runtime node discovery.
- Samsung One UI, Xiaomi MIUI/HyperOS: partial debloat catalogues, same tuning
  engine.
- Unsupported: devices where the kernel hides `cpufreq`, or where the vendor
  blocks sysfs writes. RAM and debloat still work.

Run `et report` for a full capability report. It lists every CPU cluster, GPU
node, thermal zone, and conflicting performance module it finds.

## Safety and recovery

See [docs/SAFETY.md](docs/SAFETY.md).

- Every original value is snapshotted before it is written.
- `et restore` and `et panic` put everything back.
- A boot guard disables the module after three incomplete boots.
- Thermal guard steps down at 78 °C and restores stock values at 85 °C.
- Magisk Safe Mode: hold Volume Down during boot.
- Manual disable: `touch /data/adb/modules/enreztweak/disable`.
- Remove all modules over ADB: `magisk --remove-modules`.

## What this module does not do

- It does not raise hardware limits. "Full power" means the highest OPP the
  kernel exposes, not a voltage or fuse unlock.
- It does not disable vendor thermal protection. `et thermal relax on` raises
  only the module's own backoff thresholds (85 / 92 °C); vendor trip points stay
  in place. It is still your risk.
- It does not bundle Apple fonts, Apple emoji, or Apple's Dynamic Island code.
- It does not make a cloud LLM free and unlimited.
- It does not claim to beat Encore Tweaks. Encore is a mature, gaming-focused
  module. EnreZ Tweaks is a broader toolkit: profiles, debloat, fonts, island,
  and Iris in one place. Performance depends on your device and kernel.
- It has not been tested on physical hardware in this repository. The shell
  logic is tested offline against a fake root; flashing is your decision.

## Build and test

```sh
(cd tests && npm ci)       # once, for the headless WebUI test
sh tools/verify.sh         # shellcheck + offline tests + WebUI + build
sh tools/build.sh          # dist/EnreZ-Tweaks-1.0.0.zip + SHA256SUMS
python3 tests/run_tests.py # 100+ offline assertions against a fake root
node tests/webui.mjs       # headless Chromium WebUI test + screenshots
shellcheck -S warning -s sh module/bin/* module/*.sh
```

`tests/run_tests.py` uses mocked `pm`, `settings`, `dumpsys`, `getprop`, `am`,
`cmd`, `appops`, `monkey`, `resetprop` and `curl`, and a fake `/sys` tree. It
covers CPU/GPU clamping, profiles, daemon state changes, debloat safety, RAM,
battery, font overlays, JSON output, Iris Unicode handling, thermal guard, boot
guard and uninstall restore.

## Suomeksi

EnreZ Tweaks on yksi Magisk-moduuli, joka hoitaa CPU-, GPU- ja RAM-säädöt,
turvallisen debloatin, iPhone-tyylisen avoimen fontin ja emojit, Dynamic
Islandin sekä Iris-tekoälyavustajan. Kaikki toimii Magiskin Action-napista.

- Asenna ZIP Magiskissa, käynnistä uudelleen, avaa Action.
- Smart-profiili: idle säästää, normaalit sovellukset 70 %, peli 100 %.
- Debloat on oletuksena palautettava (`pm disable-user`), ei poista mitään.
- Apple-fontteja tai Apple-emojeja ei jaeta tekijänoikeussyistä. Inter ja
  Twemoji ovat avoimia.
- "Rajaton" Iris onnistuu oikeasti vain paikallisella Ollama-mallilla. Pilvi-
  malleilla on aina kiintiö.
- Palautus: `et restore`, `et panic`, tai Magisk Safe Mode (Volume Down).

## License and credits

GPL-3.0. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

- Inter font: SIL OFL 1.1, The Inter Project Authors.
- Twemoji: CC-BY 4.0 graphics, Apache-2.0 font code, Mozilla / Twitter.
- SmartIsland: GPL-3.0, agupta07505. Downloaded at runtime, not bundled.
- Magisk module template: GPL-3.0, topjohnwu.
