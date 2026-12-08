# EnreZ Tweaks

A single Magisk / KernelSU / APatch module for rooted Android phones:
smart CPU and GPU profiles, kernel VM tuning, reversible debloat, an
iPhone-style open font, emoji pack and Apple-emoji converter, an Apple-like built-in Dynamic Island,
custom/auto screen tuning, and a DeepSeek-first on-demand assistant called Iris.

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
| Smart mode | Screen off / idle → 40 % + powersave. Normal app → 85 %. Game in the foreground → 100 %. |
| RAM | `vm.*` sysctls, safe `am kill-all`, `drop_caches`, `fstrim`, zram status. |
| Debloat | Curated catalogs with safe / caution / never levels. Default action is `pm disable-user` (reversible). |
| Battery | Adaptive battery, scan-off, app standby, device idle, CPU idle governor. |
| Font | Open SF-like **Inter** (SIL OFL) overlaid on the active sans-serif family. Optional user-supplied SF Pro via `et font apple`. |
| Emoji | Open **Twemoji** (CC-BY 4.0). Optional Apple Color Emoji converted from a user-supplied TTC. Apple assets are never bundled. |
| Dynamic Island | Built-in **EnreZ Island** APK, bundled and signed. Apple-like black pill, camera dot, spring expansion, notification/music progress, charging, profile and temperature, plus an **Iris** button. SmartIsland is optional. |
| Screen | OLED-like, **auto** and **custom** modes. Night light, colour, temperature, peak/min Hz, animations, brightness. All reversible. |
| Iris AI | On-demand CLI assistant with web search. **DeepSeek local by default** (Ollama, no key, unlimited), DeepSeek API, Ollama, OpenRouter, OpenAI, Groq, Grok/xAI, Gemini. No daemon, no wake lock, no bundled key. Also opens from the island. |
| Safety | Boot guard, snapshots, thermal guard, panic restore, full uninstall restore. |

## Install

Requirements:

- Android 8.0+ (API 26+), rooted with Magisk 20.4+, KernelSU, or APatch.
- An unlocked bootloader is normally required to root. This voids warranties.
- No custom kernel is required. A custom kernel can expose more OPPs.

1. Download [EnreZ-Tweaks-1.3.8.zip](EnreZ-Tweaks-1.3.8.zip) from this repository, or from Releases.
2. Magisk → Modules → Install from storage → pick the ZIP.

SHA-256: `fd2555efdb2be2d7d5dd4acd8ff5f783a840cb1fc186a8625d6cf1f049b3f11d`
3. Reboot.
4. Magisk → Modules → EnreZ Tweaks → **Action**.

On the first boot it starts in **Smart** mode. Change the profile from the
Action menu. The module does not replace system files at install time.

## Profiles

| Profile | Idle | Normal app | Demanding task |
|---|---|---|---|
| Performance | 100 % | 100 % | 100 % |
| **Smart** (default) | 40 % + powersave | 85 % | 100 % |
| Balanced | 35 % + powersave | 70 % | 100 % |
| Battery | 30 % + powersave | 50 % | 50 % |
| Gaming | 50 % | 80 % | 100 % |
| Custom | your caps | your caps | your caps |

A demanding task is detected from real CPU busy time and load average, not from
a fixed game list. The first sample at or above 75 % enters `demand` and gives
100 %. It stays there for a 20-second hold and then needs three samples below
45 % before stepping down. `games.txt` still exists as an optional manual
override, but it is off by default.

"Percent" is a percentage of the kernel's own `cpuinfo_max_freq` for each
cluster. The module picks the highest real OPP at or below that point. It never
writes a frequency outside `[cpuinfo_min_freq, cpuinfo_max_freq]`.

## Advanced controls

The WebUI **More** tab exposes the controls that used to be terminal-only:

- Demand boost on/off.
- Thermal relax on/off (85 °C module backoff; vendor thermal trips untouched).
- RAM profile: auto, performance, balanced, battery.
- Battery profile: auto, aggressive, balanced, off.
- Custom GPU cap from 10 to 100 %.
- Daily update check and opt-in automatic install.

Every action now shows a running state, a result toast and a **Last action**
line on the Home tab, so it is clear whether it actually ran.

## Action menu

```
 1) Performance   2) Smart   3) Balanced   4) Battery   5) Gaming   6) Custom
 7) Free RAM      8) Debloat 9) Font/emoji 10) Dynamic Island 11) Iris AI
12) Report       13) Restore stock        14) Self-test       15) WebUI
16) Screen / display modes               17) Tweaks & status
18) Device check 19) Optimize now        20) Updates / auto update
```

The Magisk Action button opens the WebUI in an external browser window, so no
numeric terminal input is needed. Set `ET_ACTION_TUI=1` only if you want the
old terminal menu.

## WebUI

- KernelSU / WebUI X / MMRL: open the module and use the native WebUI.
- Magisk: the Action button starts a local WebUI and opens it in the browser.
  It binds to `127.0.0.1`, uses a random token, and stops after 15 minutes.
- If the browser cannot open, the script falls back to the terminal menu. Use
  **20) Updates** there for update control.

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
  font stack cannot render directly. The repo includes an MIT-licensed
  converter (`tools/convert-apple-emoji.sh`) for a user-supplied TTC. The module
  never downloads or bundles Apple assets.
- SF Pro: `et font apple /sdcard/SF-Pro.otf` overlays a file you supply.
- Apple Color Emoji: convert on a PC, copy the TTF to the phone, then
  `et emoji apple /sdcard/AndroidColorEmoji.ttf`. See
  [docs/APPLE.md](docs/APPLE.md).
- Font and emoji overlays are opt-in. Reboot after applying. Remove them from
  the same menu.

```sh
et font apply inter
et font apply custom /sdcard/MyFont.ttf
et font apple /sdcard/SF-Pro.otf
et font restore
et emoji twemoji
et emoji custom /sdcard/AndroidEmoji.ttf
et emoji apple /sdcard/AndroidColorEmoji.ttf
et emoji off
```

## Dynamic Island

Open **Magisk → EnreZ Tweaks → Action → 10) Dynamic Island → 1) Install /
repair**. The Action menu installs the bundled **EnreZ Island** APK
(`com.enrez.island`) with `pm install` and grants:

- display over other apps,
- notification listener access,
- background run app-op,
- battery optimisation exemption.

The island is our own GPL-3.0 Android overlay. It is Apple-like, not Apple's
code: a black 124x36 dp pill with a camera dot, a spring/overshoot expansion to
a 372x78 dp card, album art, notification and music progress bars, charging
progress and a profile-coloured camera ring. Long-press the pill to hide it for
five minutes. It needs no network permission and no account.

Everything is available in the Action menu: install/repair, start, stop, open,
status, uninstall, and the optional SmartIsland fallback. Tap the island to
expand it, then tap **Iris** to ask a question without leaving the island.

SmartIsland is **not** bundled and is no longer the default. Uninstalling the
module removes the built-in island and its listener entry.

## Iris AI

Open **Magisk → EnreZ Tweaks → Action → 11) Iris AI**. The menu has Setup,
Chat, Status, One question and Reset history. Iris runs only when you ask; there
is no service, no wake lock and no background process.

Default: **DeepSeek locally** through Ollama. If Ollama is already installed on
the phone or LAN, pull the model once and keep the server running:

```sh
ollama pull deepseek-r1:1.5b
ollama serve
```

Then choose **1) DeepSeek local** in the Action setup menu. On the island, tap
the pill and then **Iris**. No `su` command is required.

Providers: DeepSeek local (default), DeepSeek API, Ollama, OpenRouter, OpenAI,
Groq, Grok/xAI, Gemini, local Grok-compatible, and any OpenAI-compatible
endpoint.

DeepSeek local runs on your phone or LAN. It needs no key and has no token
quota; the real limit is RAM and speed. `deepseek-r1:1.5b` is the phone-friendly
default; use a larger tag if your device can carry it. Cloud DeepSeek uses your
official API key. Grok weights are not public, so "local Grok" remains a
separate optional provider.

**About "unlimited":** no hosted LLM is unlimited without a quota. Iris gives
you three honest options:

1. Your own key on a free-tier provider.
2. A paid provider, if you choose one.
3. **DeepSeek / Ollama on the phone or LAN** — genuinely unlimited, because
   the model runs on hardware you own. It needs enough RAM for the model you
   pick.

Web search uses DuckDuckGo HTML by default. The model can request a search with
a single `SEARCH:` line; the script runs the search and sends the results back.

## Updates

The module ships `update.json` for the native Magisk/KernelSU/APatch updater and
also has an in-module checker:

- **Action → 20) Updates** — check, download, install, auto-check on/off.
- **WebUI → Report → Module update** — check or download and install.
- Auto-check runs once a day after boot. Auto-install is off by default; turn it
  on from the same menu if you want unattended updates.
- Downloads are checked against the SHA-256 in `update.json` when present.

The release metadata and ZIP are published under GitHub Releases, so the
`updateJson` URL stays stable across versions.

## Compatibility

See [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md). Short version:

- Primary target: OxygenOS / ColorOS / Realme UI.
- **OnePlus Nord CE 3 Lite 5G** (CPH2467/CPH2465, SM6375): dedicated profile,
  120 Hz display ceiling and an Action-menu device check.
- Stock AOSP and custom ROMs: best effort, based on runtime node discovery.
- Samsung One UI, Xiaomi MIUI/HyperOS: partial debloat catalogues, same tuning
  engine.
- Unsupported: devices where the kernel hides `cpufreq`, or where the vendor
  blocks sysfs writes. RAM and debloat still work.

Use **Action → 12) Compatibility report** for every CPU cluster, GPU node,
thermal zone and conflicting performance module. Use **Action → 18) Device
compatibility check** for PASS/FAIL/WARN acceptance checks on the phone.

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
  It does provide a converter for a user-supplied Apple Color Emoji TTC and an
  overlay path for a user-supplied SF Pro file.
- It does not make a cloud LLM free and unlimited. A local model is unlimited
  only because it runs on your own hardware.
- It does not claim to beat Encore Tweaks. Encore is a mature, gaming-focused
  module. EnreZ Tweaks is a broader toolkit: profiles, debloat, fonts, island,
  and Iris in one place. Performance depends on your device and kernel.
- It has not been tested on physical hardware in this repository. The shell
  logic is tested offline against a fake root; flashing is your decision.

## Build and test

```sh
(cd tests && npm ci)       # once, for the headless WebUI test
sh tools/verify.sh         # shellcheck + offline tests + WebUI + build
sh tools/build.sh          # dist/EnreZ-Tweaks-1.3.8.zip + SHA256SUMS
sh tools/build-island.sh   # rebuild island APK (needs JDK 17 + Android SDK 34)
tools/convert-apple-emoji.sh AppleColorEmoji.ttc AndroidColorEmoji.ttf
python3 tests/run_tests.py # 200+ offline assertions against a fake root
node tests/webui.mjs       # Playwright/Chromium WebUI test + screenshots
shellcheck -S warning -s sh module/bin/* module/*.sh
```

`tests/run_tests.py` uses mocked `pm`, `settings`, `dumpsys`, `getprop`, `am`,
`cmd`, `appops`, `monkey`, `resetprop` and `curl`, and a fake `/sys` tree. It
covers CPU/GPU clamping, profiles, daemon state changes, debloat safety, RAM,
battery, font overlays, JSON output, Iris Unicode handling, thermal guard, boot
guard, uninstall restore, the built-in island install/uninstall flow, display
OLED/auto/custom save/restore and the Nord CE 3 Lite profile.

## Suomeksi

EnreZ Tweaks on yksi Magisk-moduuli, joka hoitaa CPU-, GPU- ja RAM-säädöt,
turvallisen debloatin, iPhone-tyylisen avoimen fontin ja emojit, sisäänrakennetun
Apple-tyylisen Dynamic Islandin, OLED/auto/custom-näytön säädöt sekä
DeepSeek-pohjaisen Iris-tekoälyavustajan. Kaikki toimii Magiskin Action-napista.

- Asenna ZIP Magiskissa, käynnistä uudelleen, avaa Action.
- Smart-profiili: idle säästää, normaalit sovellukset 85 %, peli 100 %.
- Debloat on oletuksena palautettava (`pm disable-user`), ei poista mitään.
- Apple-fontteja tai Apple-emojeja ei jaeta tekijänoikeussyistä. Inter ja
  Twemoji ovat avoimia. Omalla Apple-fontilla: `et font apple`, ja Apple Color
  Emojin voi muuntaa PC:llä `tools/convert-apple-emoji.sh`:lla.
- Dynamic Island on oma `com.enrez.island`-sovellus: Apple-tyylinen, ei Apple'n
  koodia. Musta pilli, kamerapiste, jousimainen avautuminen ja edistymispalkit.
- Iris on oletuksena DeepSeek paikallisesti Ollamella: `ollama pull
  deepseek-r1:1.5b`, ei avainta, ei token-kiintiötä. DeepSeek API ja muut
  pilvet tarvitsevat oman avaimen.
- OLED-tyylinen tila ei tee LCD-paneelista oikeaa OLEDia; se on tumma/yö-tila.
  Auto- ja custom-tilat säätävät virkistystaajuutta, väriä, lämpötilaa ja
  kirkkautta; kaikki palautuu `et display restore` -komennolla.
- Palautus: `et restore`, `et panic`, tai Magisk Safe Mode (Volume Down).

## License and credits

GPL-3.0. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

- Inter font: SIL OFL 1.1, The Inter Project Authors.
- Twemoji: CC-BY 4.0 graphics, Apache-2.0 font code, Mozilla / Twitter.
- EnreZ Island: GPL-3.0, EnreZ Tweaks contributors. Bundled and signed.
- SmartIsland: GPL-3.0, agupta07505. Optional download, not bundled.
- apple-emoji-ttf converter: MIT, samuelngs. Host tool, Apple font not bundled.
- Magisk module template: GPL-3.0, topjohnwu.
