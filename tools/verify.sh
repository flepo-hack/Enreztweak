#!/bin/sh
# Run every check the CI runs, locally.
# shellcheck shell=sh
set -eu
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

echo "== shell syntax / shellcheck =="
if command -v shellcheck >/dev/null 2>&1; then
    find module tools tests -type f \( -name '*.sh' -o -name 'et' -o -name 'iris' -o -name 'api' -o -path '*/tests/mock/*' \) -not -path '*/node_modules/*' -print0 |
        xargs -0 shellcheck -S warning -s sh
else
    echo "shellcheck not installed; running sh -n"
    find module tools tests -type f \( -name '*.sh' -o -name 'et' -o -name 'iris' -o -name 'api' -o -path '*/tests/mock/*' \) -not -path '*/node_modules/*' -exec sh -n {} \;
fi

echo "== offline tests =="
python3 tests/run_tests.py

if [ -d tests/node_modules ] && { [ -x /usr/bin/chromium ] || [ -x /usr/bin/google-chrome ]; }; then
    echo "== webui test =="
    if [ -x /usr/bin/google-chrome ]; then export CHROMIUM_PATH=/usr/bin/google-chrome; fi
    node tests/webui.mjs
else
    echo "== webui test skipped (install tests/node_modules and Chromium) =="
fi

echo "== build =="
sh tools/build.sh
