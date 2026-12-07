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

## EnreZ Island (built-in Dynamic Island)

- Author: EnreZ Tweaks contributors
- License: GPL-3.0 (same as this repository)
- Files: `island/`, `module/assets/apk/EnreZIsland.apk`
- Notes: our own Android overlay app. It is bundled in the module ZIP and
  needs no download. It reads a small public status file written by the module
  and uses the Android notification-listener and overlay APIs. No network
  permission is requested.

## SmartIsland (optional Dynamic Island fallback)

- Author: agupta07505
- License: GPL-3.0
- Source: https://github.com/agupta07505/SmartIsland
- Notes: **not bundled** and no longer the default. `et island install
  smartisland` downloads the official APK from GitHub Releases, verifies
  SHA-256 `1b2cfc235eb1bcb7f49400b9b14f3fb5d373a7858652d26e7c97b694acf0c52e`,
  and installs it with Android's package manager.

## apple-emoji-ttf (host converter)

- Author: samuelngs and contributors
- License: MIT
- Source: https://github.com/samuelngs/apple-emoji-ttf
- Files: `tools/apple_emoji/`, `tools/convert-apple-emoji.sh`
- Notes: converts a **user-supplied** Apple Color Emoji TTC (sbix) into a
  CBDT/CBLC TTF that Android can render. The Apple font is not included. See
  `tools/apple_emoji/LICENSE` and `tools/apple_emoji/VENDORED.md`.

## Magisk module template

- Files: `module/META-INF/com/google/android/update-binary`,
  `module/META-INF/com/google/android/updater-script`
- Copyright: topjohnwu and Magisk contributors
- License: GPL-3.0
- Source: https://github.com/topjohnwu/Magisk

## Apple assets

Apple SF Pro, Apple Color Emoji, and Apple's Dynamic Island implementation are
proprietary and are **not** included, downloaded, or redistributed by this
project. The bundled font is Inter; the bundled emoji font is Twemoji; the
bundled island is our own EnreZ Island. If you supply your own legally obtained
Apple font, `et font apple <path>` can overlay SF Pro (OTF/TTF). Apple Color
Emoji is `sbix`, which Android cannot render; `tools/convert-apple-emoji.sh`
converts a user-supplied TTC to CBDT/CBLC on a PC, then `et emoji apple <path>`
installs the result. You are responsible for Apple's licence.
