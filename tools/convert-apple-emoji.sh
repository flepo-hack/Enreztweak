#!/usr/bin/env sh
# Convert a user-supplied Apple Color Emoji TTC/TTF (sbix) into an Android
# CBDT/CBLC TTF. The Apple font is never bundled; you must own a copy and
# respect Apple's licence.
set -eu

ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
INPUT=${1:-}
OUTPUT=${2:-}
FONT_NUMBER=${3:-0}

[ -n "$INPUT" ] && [ -n "$OUTPUT" ] || {
    echo "usage: $0 /path/AppleColorEmoji.ttc /path/AndroidColorEmoji.ttf [font-number]" >&2
    exit 1
}
[ -r "$INPUT" ] || { echo "error: cannot read $INPUT" >&2; exit 1; }

if ! python3 -c 'import fontTools, PIL, yaml, uharfbuzz' 2>/dev/null; then
    echo "missing Python modules: fontTools, Pillow, PyYAML or uharfbuzz" >&2
    echo "install: python3 -m pip install fonttools Pillow PyYAML uharfbuzz" >&2
    exit 1
fi

PYTHONPATH="$ROOT/tools/apple_emoji" python3 "$ROOT/tools/apple_emoji/cli.py" \
    -c "$ROOT/tools/apple_emoji/configs/linux.yaml" \
    -i "$INPUT" -o "$OUTPUT" --font-number "$FONT_NUMBER"

printf 'converted: %s\n' "$OUTPUT"
printf 'copy it to the phone and run: et emoji apple %s\n' "$OUTPUT"
