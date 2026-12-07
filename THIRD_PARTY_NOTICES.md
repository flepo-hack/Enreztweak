# Third-party notices

EnreZ Tweaks is GPL-3.0. The following third-party assets and code are included
or downloaded at runtime. Their licenses apply to those parts.

## Inter

- Files: `module/assets/fonts/inter/Inter-*.ttf`, `OFL.txt`
- Copyright: The Inter Project Authors
- License: SIL Open Font License 1.1
- Source: https://github.com/rsms/inter and
  https://github.com/google/fonts/tree/main/ofl/inter
- Notes: static instances were generated from the upstream variable font with
  `tools/gen_fonts.py`. The font is bundled, not downloaded.

## Twemoji

- File: `module/assets/fonts/emoji/Twemoji.Mozilla.ttf`
- Graphics copyright: Twitter, Inc. and other contributors
- Graphics license: CC-BY 4.0
- Font code copyright: Mozilla Foundation
- Font code license: Apache License 2.0
- Source: https://github.com/mozilla/twemoji-colr
- Notes: the font is bundled. Attribution is kept in
  `module/assets/fonts/emoji/LICENSE.md`.

## SmartIsland (Dynamic Island)

- Author: agupta07505
- License: GPL-3.0
- Source: https://github.com/agupta07505/SmartIsland
- Notes: **not bundled**. `et island install` downloads the official APK from
  GitHub Releases, verifies SHA-256
  `1b2cfc235eb1bcb7f49400b9b14f3fb5d373a7858652d26e7c97b694acf0c52e`, and
  installs it with Android's package manager. If the upstream release changes,
  update `ET_ISLAND_SHA` in `module/bin/et-island.sh`.

## Magisk module template

- Files: `module/META-INF/com/google/android/update-binary`,
  `module/META-INF/com/google/android/updater-script`
- Copyright: topjohnwu and Magisk contributors
- License: GPL-3.0
- Source: https://github.com/topjohnwu/Magisk

## Apple assets

Apple SF Pro, Apple Color Emoji, and Apple's Dynamic Island implementation are
proprietary and are **not** included, downloaded, or redistributed by this
project. The font pack is Inter; the emoji pack is Twemoji; the island is
SmartIsland. If you supply your own legally obtained Apple-compatible font, the
module can install it from a local file. AppleColorEmoji.ttf uses the `sbix`
format, which Android cannot render; use an Android-compatible conversion only
if you have the right to do so.
