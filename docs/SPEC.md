# EnreZ Tweaks — build specification

Status: implemented in this repository. This document is the contract the code
is built against. It is also the answer to "what exactly does this module do,
and what does it refuse to pretend to do".

## 1. Product

A single Magisk / KernelSU / APatch module for rooted Android phones. It is
installed as a normal module ZIP, needs no companion APK, and exposes its whole
feature set from the Magisk **Action** button. A WebUI is included for root
managers that support `webroot/` (KernelSU, WebUI X, MMRL). On Magisk the Action
button starts the local-only WebUI and opens it in an external browser window;
no numeric terminal input is required. `ET_ACTION_TUI=1` keeps the old terminal
menu as a fallback.

Target users: people who want real, reversible tuning without a custom kernel.
Primary target ROM: OxygenOS / ColorOS (OnePlus / OPPO / Realme). Stock AOSP and
custom ROMs are supported on a best-effort, node-discovery basis.

## 2. Hard requirements

| # | Requirement | Implementation |
|---|---|---|
| R1 | Works from the Magisk Action button | `action.sh` external WebUI, terminal fallback, plus WebUI bridge |
| R2 | CPU profiles: full power, smart, balanced, battery, gaming | `bin/et-cpu.sh` + `bin/et-daemon.sh` |
| R3 | Smart mode: idle saves power, normal load ≈85 %, game =100 % | daemon state machine |
| R4 | GPU tuning, including Vulkan opt-in and per-device paths | `bin/et-gpu.sh` |
| R5 | RAM tuning and safe background cleanup | `bin/et-ram.sh` |
| R6 | Debloat catalog with safe/reversible removal | `bin/et-debloat.sh` + `config/debloat-*.txt` |
| R7 | Battery tuning | `bin/et-battery.sh` |
| R8 | iPhone-style font (open SF-like face) | `bin/et-font.sh` + bundled Inter |
| R9 | iPhone-style emoji (open fallback, user-supplied Apple font supported) | `bin/et-font.sh` |
| R10 | Apple-like Dynamic Island with Iris button | `island/` + `bin/et-island.sh` (bundled GPL-3.0 app) |
| R11 | Iris AI assistant, on-device CLI, web search, no background process | `bin/iris` |
| R12 | Stock / custom ROM / OxygenOS compatibility checks | `bin/et-detect.sh` |
| R13 | No brick: boot guard, panic restore, full uninstall restore | `post-fs-data.sh`, `service.sh`, `uninstall.sh` |
| R14 | Everything reversible | state snapshots in `/data/adb/enreztweak/state` |

## 3. Non-goals and honest limits

These are deliberately not claimed, because claiming them would be false:

1. **No module can exceed the kernel's own limits.** "Unlock full power" means
   "use the highest frequency/OPP the kernel exposes, with the governor set to
   performance". It does not raise hardware fuses, voltage rails, or vendor
   thermal caps.
2. **Thermal protection is not disabled by default.** The module has an
   opt-in thermal-relax mode with a hard emergency cutoff, but the default
   keeps vendor thermal mitigation intact. A phone that cooks itself is not an
   optimization.
3. **Apple SF Pro and Apple Color Emoji are proprietary and are not
   redistributed.** The font pack ships Inter (SIL OFL), which is an open,
   SF-like face. The emoji pack ships Twemoji (open). If the user legally owns
   Apple font files, `et-font.sh` can install them from a file the user
   supplies; the module never downloads them.
4. **"Dynamic Island exactly like iPhone" is an app, not a kernel tweak.** The
   module bundles its own open-source `com.enrez.island` app: black pill, camera
   dot, spring expansion, progress bars. The result is an Android implementation
   of the island, not Apple's proprietary code.
5. **Iris cannot be both cloud-quality, free and unlimited.** No hosted LLM is
   unlimited without a quota. Iris supports (a) any OpenAI-compatible endpoint
   with the user's key, (b) free-tier providers, and (c) a fully local Ollama /
   llama.cpp endpoint, which is genuinely unlimited because the model runs on
   hardware the user owns. There is no hidden key and no token resale.
6. **Not every sysfs node exists on every device.** The module discovers nodes
   at runtime, writes only to nodes that exist and are writable, clamps values
   to the kernel's own min/max, and skips the rest. The compatibility report
   tells the user exactly what was found.
7. **No silent app uninstalls.** Debloat defaults to `pm disable-user`, which is
   reversible with one command. Permanent uninstall is a separate, explicit
   choice.

## 4. Profiles

| Profile | Idle | Normal app | Demanding task |
|---|---|---|---|
| `performance` | 100 % | 100 % | 100 % |
| `smart` (default) | 40 % + powersave | 85 % | 100 % |
| `balanced` | 35 % + powersave | 70 % | 100 % |
| `battery` | 30 % + powersave | 50 % | 50 % |
| `gaming` | 50 % | 80 % | 100 % |
| `custom` | user caps | user caps | user caps |

"Demanding task" is detected dynamically from CPU busy time and load average.
The first sample at or above 75 % enters `demand` state and uses 100 %; a
20-second hold and three samples below 45 % release it. The old `config/games.txt` registry is an
optional manual override and is off by default. "Idle" means screen off, or load
below the idle threshold with no foreground app. Everything is a percentage of the kernel's own `cpuinfo_max_freq` per
cluster, mapped onto that cluster's `scaling_available_frequencies` so only
real OPPs are written.

## 5. Safety model

- **Boot guard.** `post-fs-data.sh` increments a counter before Android boots.
  `service.sh` clears it after `sys.boot_completed=1`. Three unfinished boots in
  a row create `disable` in the module directory and the module stays off. A gap
  of more than ten minutes between boots, or a manual re-enable after the guard
  fired, starts a fresh count. Magisk's own Safe Mode remains the first net.
- **No blocking in early boot.** `post-fs-data.sh` does bookkeeping only.
  All tuning happens in `service.sh` after boot.
- **Snapshot before write.** Original governor, min/max frequency, GPU levels,
  sysctls and settings are saved under `/data/adb/enreztweak/state/`.
- **Clamping.** Every frequency write is clamped to `[cpuinfo_min_freq,
  cpuinfo_max_freq]`; every GPU pwrlevel is clamped to `[0, num_pwrlevels-1]`.
- **Writable check.** `et_safe_write` verifies the node exists, is a regular
  sysfs file, and accepts the write. A failed write is logged, never fatal.
- **Thermal guard.** The daemon reads thermal zones every loop. Above
  `THERMAL_LIMIT_C` it steps down to the battery profile; above
  `THERMAL_EMERGENCY_C` it restores stock values until the device cools.
- **Panic restore.** Action menu item 13 restores every snapshot and stops the
  daemon without rebooting.
- **Uninstall.** `uninstall.sh` restores snapshots, removes module settings and
  leaves user logs in `/data/adb/enreztweak/logs` for diagnosis.
- **Font opt-in.** Font/emoji overlays are never applied by the installer.
  They are an explicit action, and `restore` removes the overlay.
- **No arbitrary remote execution.** The WebUI bridge only accepts a fixed
  command whitelist. It binds to `127.0.0.1`, uses a random token, and dies with
  the Action session.

## 6. Compatibility strategy

`et-detect.sh` records:

- SoC: `/proc/device-tree/model`, `/proc/cpuinfo`, `ro.board.platform`,
  `ro.soc.model`, `ro.hardware`.
- ROM: `ro.build.version.oplusrom`, `ro.build.version.oxygenos`,
  `ro.mi.os.version.name`, `ro.build.display.id`, `ro.build.version.release`.
- Root manager: `$MAGISK_VER`, `$KSU`, `$APATCH`, `magisk -V`.
- CPU clusters and governors, GPU driver paths, thermal zones, zram, cgroup
  v2, SELinux state, A/B slots, dynamic partitions.
- Other performance modules that commonly conflict (Encore, FDE, thermal
  disablers, governor changers). The report warns; it does not auto-disable
  another author's module.

## 7. Iris AI

- Runs only when invoked. No service, no wake lock, no background process.
- Opens from the expanded island's Iris button or the Action menu.
- Default provider: `deepseek-local` through Ollama (`deepseek-r1:1.5b`), no
  key, no token quota.
- Other providers: `deepseek` (official API), `ollama`, `openai`, `openrouter`,
  `groq`, `gemini`, `grok`, `custom` (OpenAI-compatible).
- Web search: DuckDuckGo HTML. Set `IRIS_SEARCH=off` to disable it.
- Conversation stored locally in `/data/adb/enreztweak/iris/history`.
- System instruction: "You are Iris. Be helpful and nice. Search the web when
  the answer depends on current facts. Say when you are not sure."
- Tool protocol is plain text (`SEARCH: ...`) so no JSON tool-call parser is
  needed on a device without `jq`.
- Config lives in `/data/adb/enreztweak/iris.conf`, mode 600.

## 8. Deliverables

- Flashable ZIP built by `tools/build.sh`, module files at ZIP root.
- `module.prop`, `customize.sh`, `post-fs-data.sh`, `service.sh`, `action.sh`,
  `uninstall.sh`, `META-INF/`.
- CLI, TUI, WebUI, config catalogs, fonts, tests, docs.
- `SHA256SUMS` for the ZIP.
- GitHub Actions workflow that builds and tests on every push.

## 9. Acceptance tests

1. `shellcheck` passes on every shell script (severity: warning).
2. `tests/run_tests.py` exercises CPU clamping, profile application/restore,
   debloat filtering, thermal guard, display modes and JSON escaping against a
   fake root.
3. `tests/webui.mjs` loads the WebUI with Playwright/Chromium, stubs the bridge,
   switches a profile, exercises display controls and captures screenshots.
4. `tools/build.sh` produces a ZIP whose root contains `module.prop`, and whose
   `customize.sh` is syntactically valid.
5. The ZIP installs in Magisk's installer logic (structure check) and
   `uninstall.sh` restores the snapshot in the fake root.
