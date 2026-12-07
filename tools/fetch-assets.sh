#!/bin/sh
# Re-download the upstream font sources and regenerate the bundled static
# Inter instances. Network required.
# shellcheck shell=sh
set -eu
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"
TMP=${TMPDIR:-/tmp}/fonts
mkdir -p "$TMP" module/assets/fonts/inter module/assets/fonts/emoji

get() {
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$1" -o "$2"
    else
        wget -q -O "$2" "$1"
    fi
}

echo "== Inter =="
get "https://raw.githubusercontent.com/google/fonts/main/ofl/inter/Inter%5Bopsz%2Cwght%5D.ttf" "$TMP/Inter-VF.ttf"
get "https://raw.githubusercontent.com/google/fonts/main/ofl/inter/Inter-Italic%5Bopsz%2Cwght%5D.ttf" "$TMP/Inter-Italic-VF.ttf"
get "https://raw.githubusercontent.com/google/fonts/main/ofl/inter/OFL.txt" module/assets/fonts/inter/OFL.txt
python3 tools/gen_fonts.py

echo "== Twemoji =="
get "https://github.com/mozilla/twemoji-colr/releases/download/v0.7.0/Twemoji.Mozilla.ttf" module/assets/fonts/emoji/Twemoji.Mozilla.ttf
get "https://raw.githubusercontent.com/mozilla/twemoji-colr/master/LICENSE.md" module/assets/fonts/emoji/LICENSE.md

echo "done"
