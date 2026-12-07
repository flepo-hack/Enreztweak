#!/system/bin/sh
# Runs before the module is deleted on the next boot.
# shellcheck shell=sh
MODDIR=${0%/*}
DATA="${ET_ROOT:-}/data/adb/enreztweak"

if [ -x "$MODDIR/bin/et" ]; then
    sh "$MODDIR/bin/et-daemon.sh" stop >/dev/null 2>&1 || true
    sh "$MODDIR/bin/et" restore >/dev/null 2>&1 || true
    sh "$MODDIR/bin/et-display.sh" restore >/dev/null 2>&1 || true
fi
if [ -x "$MODDIR/bin/et-island.sh" ]; then
    sh "$MODDIR/bin/et-island.sh" uninstall all >/dev/null 2>&1 || true
fi

rm -f "$DATA/et" "$DATA/iris" "$DATA/webui.token" 2>/dev/null || true
rm -rf "$DATA/state" "$DATA/cache" "$DATA/iris" "$DATA/iris.conf" "$DATA/config.conf" 2>/dev/null || true
rm -f "${ET_ROOT:-}/data/local/tmp/SmartIsland.apk" 2>/dev/null || true
rm -f "${ET_ROOT:-}/data/local/tmp/enreztweak_public" 2>/dev/null || true
rm -f "${ET_ROOT:-}/sdcard/Android/data/com.enrez.island/files/status" 2>/dev/null || true

# Keep logs for diagnosis. Remove them manually if you want a clean slate.
printf 'uninstalled %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" >>"$DATA/logs/enreztweak.log" 2>/dev/null || true
exit 0
