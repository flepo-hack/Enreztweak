## 1.3.8

- Restore live responsiveness: WebUI refresh is 2 s and the daemon loop is 2 s.
- Keep the cost low with static status caching (60 s), debloat cache (300 s),
  island cache (60 s) and no DOM redraw when values are unchanged.
- Refresh immediately when the browser tab becomes visible again.
- Smart demand can reach 100% within roughly one daemon sample.

## 1.3.7

- Faster WebUI and lower background load: cached debloat/island summaries,
  slower polling and a 10 s daemon interval.
- Clear action feedback: running toast, result toast, and a Last action line
  with the timestamp.
- New More tab: demand boost, thermal relax, RAM/battery profiles, custom GPU
  cap, daily update check and opt-in auto-install.
- Plain-language notes on the Home and More tabs.
- Real HTTP CGI + Chromium smoke test passes with no console errors.

## 1.3.6

- Rebuild the status JSON directly from escaped fields instead of splicing
  the detect payload. This removes the malformed boundary that caused
  `Invalid JSON from the WebUI bridge`.
- Escape every string field, including cluster names and governors.
- Keep numeric fields numeric with a safe fallback.
- Reject incomplete status objects in the WebUI instead of rendering undefined.

## 1.3.5

- Smart normal cap is now 85% (one-time migration from the old 70% default).
- Demand mode jumps to 100% on the first high-load sample.
- A 20-second hold plus 3 low samples prevents 85/100 bouncing and lag spikes.
- Status JSON sanitizes CR/LF and display/GPU values before appending.
- WebUI requires a valid status object instead of rendering undefined fields.
- JSON parser tries control-character-normalized payloads and only accepts
  objects that contain the API `ok` key.

## 1.3.4

- Status JSON removes CR/LF from the detect payload and escapes display/GPU
  mode before appending.
- WebUI JSON parser tries raw, newline-normalized and tab-normalized variants
  and every possible object start, so prefixed or multi-line payloads parse.
- Better regression coverage for pretty/ prefixed bridge output.

## 1.3.3

- Fix invalid status JSON on devices where the detect payload ends with CR
  or extra whitespace.
- WebUI JSON parser now extracts the first complete object and accepts
  multi-line or prefixed output instead of parsing line by line.
- Status payload is normalized before the extra fields are appended.
- Regression coverage uses prefixed, pretty-printed JSON.

## 1.3.2

- Fix `Unexpected end of JSON input` from the local WebUI bridge: the CGI now
  returns JSON even when `et api` produces no output.
- WebUI reads the response body as text and reports empty or invalid JSON
  clearly instead of throwing from `Response.json()`.
- Local bridge uses GET and marks the CGI executable after copying it.
- Explicit `Failed to connect to the JNI bridge` message for KernelSU/WebUI X.

## 1.3.1

- WebUI shows an explicit `Failed to connect to the JNI bridge` error when the
  KernelSU/WebUI X bridge is missing or throws, instead of a vague token error.
- Local WebUI bridge failures are labelled separately.
- Reproducible module ZIP builds (fixed timestamps).

## 1.3.0

- Magisk Action now opens the WebUI in an external browser window. The numeric
  terminal menu is only a fallback (`ET_ACTION_TUI=1`).
- Auto update: `update.json`, native `updateJson`, daily background check,
  Action/WebUI update controls, SHA-256 verification, and optional auto-install.
- Dynamic demanding-task detection: real CPU busy/load hysteresis drives a
  `demand` state with 100 % CPU/GPU caps. No fixed game list is required;
  `games.txt` is optional and off by default.
- New CLI: `et update check|download|install|auto|install-auto|status` and
  `et demand on|off`.
- Tests: 206 offline assertions and 21 Playwright WebUI checks.
- Version 1.3.0, versionCode 13000.

## 1.2.1

- Iris is now openable from the island: tap the expanded pill and then **Iris**.
  The new `IrisActivity` runs one question through the module CLI and exits.
- The Magisk Action menu is now the primary interface. Added **17) Tweaks &
  status**, **18) Device compatibility check**, **19) Optimize now** and a
  **Restore saved display** entry.
- New CLI helpers: `et optimize`, `et gpu-mode`, `et vulkan`, `et autoswitch`.
- README, SAFETY, COMPATIBILITY, APPLE and WebUI text now point to the Action
  menu instead of `su` commands.
- Tests: 196 offline assertions and 19 Playwright WebUI checks.
- Version 1.2.1, versionCode 12010.

# Changelog

## 1.2.0

- **Iris is now DeepSeek-first.** The default provider is `deepseek-local`
  through Ollama (`deepseek-r1:1.5b`) with no key and no token quota. Add
  `deepseek` for the official DeepSeek API with your key. Setup menu, status,
  WebUI and tests updated.
- **EnreZ Island is much closer to Apple's Dynamic Island.** New 124x36 dp black
  pill with a camera dot, spring/overshoot expansion, 372x78 dp expanded card,
  pure-black rounded surface, album art, notification and music progress bars,
  charging progress, profile-coloured camera ring, and cutout-safe placement.
  Still independent Android code, not Apple's implementation.
- **Display modes are now fully customisable.**
  - `et display auto on|off`: adaptive night mode, 120 Hz peak / 60 Hz minimum,
    auto brightness, 1x animations.
  - `et display custom`: interactive wizard for peak/min Hz, night mode,
    temperature, animations, brightness and colour.
  - `et display set peak|min|night|temp|anim|brightness|color <value>` for
    scripting.
  - `et display color vivid|natural|srgb|auto` and
    `et display temp 2200-6500|auto`.
  - Every value is saved; `et display restore` reverts all of it.
- WebUI screen card gains Auto on/off, colour, night, temperature and brightness
  controls. Playwright test expanded to 17 checks.
- Build scripts now work without the `zip`/`unzip` host tools by falling back
  to Python's `zipfile`; `tools/verify.sh` falls back to `sh -n` when
  `shellcheck` is unavailable.
- Version 1.2.0, versionCode 12000.

## 1.1.0

- Built-in **EnreZ Island** APK (`com.enrez.island`), bundled and signed.
  Black pill overlay with notifications, music, charging, profile, state and
  temperature. Long-press hides it for 5 minutes. Install, start, stop, open,
  status and uninstall from CLI, terminal UI and WebUI. SmartIsland remains an
  optional fallback.
- **OLED-like screen** helper: dark UI, warm night display, reduced bright
  colours, 0.5x animations, 120 Hz peak / 60 Hz minimum. Every value is saved
  and restored. Separate night, refresh and brightness controls.
- **OnePlus Nord CE 3 Lite 5G** profile (CPH2467/CPH2465, SM6375, Adreno 619,
  IPS LCD 120 Hz) plus `et device` and `et device-check` acceptance tests.
- **Iris** gains Grok/xAI and a local Grok-compatible (OpenAI API) provider.
  Local mode needs no key and no token quota; Grok weights are not public, so
  local mode uses any local model, including a Grok-style fine-tune.
- **Apple font path**: `et font apple <path>` overlays a user-supplied SF Pro
  OTF/TTF. `et emoji apple <path>` accepts a CBDT/CBLC conversion.
- Vendored MIT **apple-emoji-ttf** converter (`tools/apple_emoji/`,
  `tools/convert-apple-emoji.sh`) turns a user-supplied Apple Color Emoji TTC
  into an Android CBDT/CBLC TTF. Apple assets are still not bundled.
- New WebUI cards: OLED-like screen, device check, updated island controls.
- Tests: 130+ offline shell checks and headless WebUI checks, including island
  install/uninstall, display restore and the Nord profile.

## 1.0.0

First release.

- Magisk / KernelSU / APatch module with Action menu and `webroot/` WebUI.
- CPU profiles: performance, smart, balanced, battery, gaming, custom.
- Smart daemon: idle / normal / game detection with foreground package and
  game engine heuristics.
- GPU control for Adreno, Mali, MediaTek and generic devfreq.
- Optional Vulkan HWUI, applied only when explicitly enabled.
- VM/RAM tuning, safe background kill, fstrim, zram status.
- Reversible debloat catalogs for AOSP, OnePlus/Oplus, Samsung, Xiaomi and
  common preloads. `never` protection plus dynamic launcher/IME protection.
- Battery settings: adaptive battery, scan-off, app standby, device idle.
- Opt-in thermal relax (`et thermal relax on`): raises only the module backoff
  to 85/92 C; vendor trip points are never written.
- Inter font pack (SIL OFL) and Twemoji emoji pack (CC-BY 4.0). Font and emoji
  overlays are independent: removing one leaves the other in place.
- Dynamic Island installer for SmartIsland (GPL-3.0), checksum verified.
- Iris AI CLI: OpenAI, OpenRouter, Groq, Gemini, Ollama, custom endpoint,
  DuckDuckGo search, local history.
- Safety: snapshots, boot guard, thermal guard, panic restore, uninstall
  restore.
- WebUI local bridge: 127.0.0.1 only, random token, temporary webroot, CGI
  command whitelist.
- Debloat package list is cached for 30 s, so a 130-package catalog does not run
  `pm list packages` 130 times.
- Offline test suite with a fake Android root and mocked commands.
- Headless Chromium WebUI test with screenshots.
- GitHub Actions build, test and tag-release workflow.

Known limits at 1.0.0:

- No physical-device test in this repository.
- Apple fonts and Apple emoji are not bundled.
- Cloud LLMs are never truly unlimited; local Ollama is.
- Thermal protection is on by default and cannot be disabled without an explicit
  opt-in.
