#!/system/bin/sh
# Late boot: apply the saved profile and start the smart daemon.
# shellcheck shell=sh
MODDIR=${0%/*}
DATA="${ET_ROOT:-}/data/adb/enreztweak"

mkdir -p "$DATA/state" "$DATA/cache" "$DATA/logs" 2>/dev/null || true
[ -f "$MODDIR/disable" ] && exit 0

_i=0
while [ -z "$(getprop sys.boot_completed 2>/dev/null)" ] && [ "$_i" -lt 90 ]; do
    sleep 2
    _i=$((_i + 1))
done
[ -n "$(getprop sys.boot_completed 2>/dev/null)" ] || exit 0

# This boot completed: reset the boot guard.
printf '0\n' >"$DATA/boot.count" 2>/dev/null || true
rm -f "$DATA/boot.last" 2>/dev/null || true

ln -sf "$MODDIR/bin/et" "$DATA/et" 2>/dev/null || true
ln -sf "$MODDIR/bin/iris" "$DATA/iris" 2>/dev/null || true

# shellcheck source=bin/et-common.sh
. "$MODDIR/bin/et-common.sh"
et_config_load

[ "${ENABLED:-1}" = "1" ] || exit 0

sh "$MODDIR/bin/et-gpu.sh" vulkan apply-boot 2>/dev/null || true
sh "$MODDIR/bin/et" apply >>"$DATA/logs/boot.log" 2>&1 || true
sh "$MODDIR/bin/et-daemon.sh" start >>"$DATA/logs/boot.log" 2>&1 || true

# Optional daily update check. It runs in the background and never blocks boot.
( sh "$MODDIR/bin/et" update maybe >>"$DATA/logs/boot.log" 2>&1 ) &

# Start the optional built-in island if the user installed it.
if et_have pm && pm path com.enrez.island >/dev/null 2>&1 && et_have am; then
    am start-foreground-service -a com.enrez.island.START \
        -n com.enrez.island/.IslandService >/dev/null 2>&1 || true
fi

exit 0
