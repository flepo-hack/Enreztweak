#!/system/bin/sh
# Magisk / KernelSU / APatch installer hook.
# shellcheck shell=sh
# shellcheck disable=SC2034
SKIPUNZIP=0

command -v ui_print >/dev/null 2>&1 || ui_print() { echo "$1"; }

ui_print " "
ui_print "  EnreZ Tweaks 1.3.1"
ui_print "  ------------------"
ui_print "  Device: $(getprop ro.product.model 2>/dev/null)"
ui_print "  ROM   : $(getprop ro.build.display.id 2>/dev/null)"
ui_print "  SDK   : $API"

if [ "${API:-0}" -lt 26 ] 2>/dev/null; then
    abort "! Android 8.0 (API 26) or newer is required."
fi

# No native binaries are shipped, so every ABI is fine.
ui_print "- ABI: ${ARCH:-unknown} (shell-only module)"

# Keep a pristine copy of module.prop so the daemon can restore the description.
[ -f "$MODPATH/module.prop" ] && cp -f "$MODPATH/module.prop" "$MODPATH/module.prop.orig"

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm_recursive "$MODPATH/bin" 0 0 0755 0755
for _s in action.sh post-fs-data.sh service.sh uninstall.sh; do
    [ -f "$MODPATH/$_s" ] && set_perm "$MODPATH/$_s" 0 0 0755
done
[ -f "$MODPATH/webroot/cgi-bin/api" ] && set_perm "$MODPATH/webroot/cgi-bin/api" 0 0 0755

mkdir -p /data/adb/enreztweak/state /data/adb/enreztweak/cache /data/adb/enreztweak/logs
chmod 700 /data/adb/enreztweak 2>/dev/null || true
chown 0:0 /data/adb/enreztweak 2>/dev/null || true

# Warn about modules that fight over the same sysfs nodes. Do not disable them.
for _m in /data/adb/modules/*; do
    [ -f "$_m/module.prop" ] || continue
    _id=$(grep '^id=' "$_m/module.prop" 2>/dev/null | cut -d= -f2-)
    [ "$_id" = "enreztweak" ] && continue
    case "$_id" in
        *encore*|*fde*|*thermal*|*perf*|*governor*|*tweak*)
            ui_print "! Conflict warning: $_id is also installed."
            ui_print "  Use one performance module at a time."
            ;;
    esac
done

ui_print "- Built-in EnreZ Island and OLED-like screen controls are included."
ui_print "- Module installed. Open Magisk -> Modules -> EnreZ Tweaks -> Action."
ui_print "- Nothing is tuned until the first Action or reboot."
ui_print " "
