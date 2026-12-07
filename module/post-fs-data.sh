#!/system/bin/sh
# Early boot: bookkeeping only. Never block, never tune here.
# shellcheck shell=sh
MODDIR=${0%/*}
DATA="${ET_ROOT:-}/data/adb/enreztweak"

mkdir -p "$DATA/state" "$DATA/cache" "$DATA/logs" 2>/dev/null || true

[ -f "$MODDIR/disable" ] && exit 0

# Boot guard: Magisk also has Safe Mode, this is a second net for our own hooks.
_now=$(date +%s 2>/dev/null || printf '0')
_last=$(cat "$DATA/boot.last" 2>/dev/null)
_count=$(cat "$DATA/boot.count" 2>/dev/null)
case "$_count" in ''|*[!0-9]*) _count=0 ;; esac
case "$_last" in ''|*[!0-9]*) _last=0 ;; esac
# A long gap means the user rebooted deliberately (for example after Safe Mode),
# so give the module a fresh set of attempts.
[ "$_last" -gt 0 ] && [ "$_now" -gt 0 ] && [ $((_now - _last)) -gt 600 ] && _count=0
# If the guard already fired once, a manual re-enable starts a fresh count.
[ "$_count" -ge 3 ] && _count=0
_count=$((_count + 1))
printf '%s\n' "$_count" >"$DATA/boot.count" 2>/dev/null || true
printf '%s\n' "$_now" >"$DATA/boot.last" 2>/dev/null || true
if [ "$_count" -ge 3 ]; then
    touch "$MODDIR/disable" 2>/dev/null || true
    printf '%s boot guard: module disabled after %s incomplete boots\n' \
        "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" "$_count" >>"$DATA/logs/enreztweak.log" 2>/dev/null || true
    exit 0
fi

# Vulkan is opt-in and must be set before SystemUI starts.
[ -f "$DATA/vulkan.on" ] && sh "$MODDIR/bin/et-gpu.sh" vulkan apply-boot 2>/dev/null || true

exit 0
