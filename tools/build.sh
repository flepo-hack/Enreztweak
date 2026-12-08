#!/bin/sh
# Build the flashable module ZIP. Run from anywhere.
# shellcheck shell=sh
set -eu

ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
MOD="$ROOT/module"
DIST="$ROOT/dist"
VERSION=$(sed -n 's/^version=//p' "$MOD/module.prop" | head -n 1)
NAME="EnreZ-Tweaks-${VERSION}"
ZIP="$DIST/${NAME}.zip"

say() { printf '\033[1m%s\033[0m\n' "$*"; }
fail() { printf '\033[31m%s\033[0m\n' "$*" >&2; exit 1; }

say "== validate module.prop =="
for key in id name version versionCode author description; do
    grep -q "^${key}=" "$MOD/module.prop" || fail "module.prop: missing ${key}"
done
grep -q '^id=enreztweak$' "$MOD/module.prop" || fail "module.prop: id must be enreztweak"
[ -f "$MOD/META-INF/com/google/android/update-binary" ] || fail "missing update-binary"
[ -f "$MOD/META-INF/com/google/android/updater-script" ] || fail "missing updater-script"
[ ! -e "$MOD/disable" ] || fail "refusing to package a disabled module"

say "== syntax check =="
_list=$(mktemp)
find "$MOD" "$ROOT/tools" "$ROOT/tests" -type f \( -name '*.sh' -o -name 'et' -o -name 'iris' -o -name 'api' -o -path '*/tests/mock/*' \) \
    -not -path '*/node_modules/*' -not -path '*/__pycache__/*' 2>/dev/null >"$_list"
if command -v shellcheck >/dev/null 2>&1; then
    while IFS= read -r f; do
        shellcheck -S warning -s sh "$f" || fail "shellcheck: $f"
    done <"$_list"
    say "shellcheck: OK"
else
    say "shellcheck not installed, skipping"
fi

while IFS= read -r f; do
    sh -n "$f" || fail "syntax error: $f"
done <"$_list"
rm -f "$_list"

say "== permissions =="
chmod 0644 "$MOD/module.prop"
chmod 0644 "$MOD/webroot"/*.html "$MOD/webroot"/*.css "$MOD/webroot"/*.js 2>/dev/null || true
chmod 0755 "$MOD/META-INF/com/google/android/update-binary" 2>/dev/null || true
chmod 0644 "$MOD/META-INF/com/google/android/updater-script" 2>/dev/null || true
chmod 0755 "$MOD/action.sh" "$MOD/post-fs-data.sh" "$MOD/service.sh" "$MOD/uninstall.sh" \
    "$MOD/customize.sh" "$MOD/bin/"* "$MOD/webroot/cgi-bin/api"

say "== package =="
mkdir -p "$DIST"
rm -f "$ZIP"
# Always use the Python packer. The zip(1) CLI adds directory entries and
# platform metadata, which makes the release artifact differ from local builds.
python3 - "$ZIP" "$MOD" <<'PY'
import os
import sys
import zipfile

out, root = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for dirpath, dirnames, files in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if d not in (".git",))
        for name in sorted(files):
            if name == ".DS_Store":
                continue
            full = os.path.join(dirpath, name)
            arc = os.path.relpath(full, root)
            info = zipfile.ZipInfo.from_file(full, arc)
            # Fixed timestamps make the ZIP byte-identical across checkouts.
            info.date_time = (2020, 1, 1, 0, 0, 0)
            with open(full, "rb") as fh:
                z.writestr(info, fh.read(), compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
PY
[ -f "$ZIP" ] || fail "zip creation failed"

say "== verify =="
python3 - "$ZIP" <<'PY' || fail "module ZIP is missing required files"
import sys
import zipfile

names = set(zipfile.ZipFile(sys.argv[1]).namelist())
required = ("module.prop", "customize.sh", "META-INF/com/google/android/update-binary")
missing = [name for name in required if name not in names]
if missing:
    print("missing: " + ", ".join(missing), file=sys.stderr)
    sys.exit(1)
PY

SIZE=$(wc -c <"$ZIP" | tr -d ' ')
SHA=$(sha256sum "$ZIP" | awk '{print $1}')
printf '%s  %s\n' "$SHA" "$(basename "$ZIP")" >"$DIST/SHA256SUMS"

say "== done =="
printf '  file : %s\n' "$ZIP"
printf '  size : %s bytes\n' "$SIZE"
printf '  sha  : %s\n' "$SHA"
