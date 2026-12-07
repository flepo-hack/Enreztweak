# Changelog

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
