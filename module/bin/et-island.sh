#!/system/bin/sh
# EnreZ Island installer. The built-in island is bundled in the module ZIP and
# needs no download. SmartIsland remains available as an optional fallback.
# shellcheck shell=sh
set -u

_BIN=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
# shellcheck source=et-common.sh
. "${_BIN}/et-common.sh"

ET_OWN_PKG="com.enrez.island"
ET_OWN_ACTIVITY="${ET_OWN_PKG}/.MainActivity"
ET_OWN_SERVICE="${ET_OWN_PKG}/.IslandService"
ET_OWN_LISTENER="${ET_OWN_PKG}/${ET_OWN_PKG}.IslandNotificationListener"
ET_OWN_APK="${MODDIR}/assets/apk/EnreZIsland.apk"

ET_SMART_PKG="com.agupta07505.smartisland"
ET_SMART_LISTENER="${ET_SMART_PKG}/${ET_SMART_PKG}.service.SmartIslandNotificationListenerService"
ET_SMART_URL="https://github.com/agupta07505/SmartIsland/releases/download/v7.6.0/SmartIsland-v7.6.0.apk"
ET_SMART_SHA="1b2cfc235eb1bcb7f49400b9b14f3fb5d373a7858652d26e7c97b694acf0c52e"
ET_SMART_TMP="${ET_ROOT:-}/data/local/tmp/SmartIsland.apk"
ET_ISLAND_STATUS_CACHE="${ET_CACHE}/island.status"
ET_ISLAND_STATUS_AT="${ET_CACHE}/island.status.at"

et_island_installed() {
    _pkg=$1
    et_have pm || return 1
    [ -n "$(pm path "$_pkg" 2>/dev/null)" ]
}

et_island_version() {
    _pkg=$1
    if et_have dumpsys; then
        dumpsys package "$_pkg" 2>/dev/null | grep -m1 versionName | sed 's/.*versionName=//'
    fi
}

et_island_grant() {
    _pkg=$1
    _listener=$2
    if et_have appops; then
        appops set "$_pkg" SYSTEM_ALERT_WINDOW allow 2>/dev/null || true
        appops set "$_pkg" RUN_IN_BACKGROUND allow 2>/dev/null || true
        appops set "$_pkg" RUN_ANY_IN_BACKGROUND allow 2>/dev/null || true
    elif et_have cmd; then
        cmd appops set "$_pkg" SYSTEM_ALERT_WINDOW allow 2>/dev/null || true
        cmd appops set "$_pkg" RUN_IN_BACKGROUND allow 2>/dev/null || true
        cmd appops set "$_pkg" RUN_ANY_IN_BACKGROUND allow 2>/dev/null || true
    fi

    if et_have pm; then
        pm grant "$_pkg" android.permission.POST_NOTIFICATIONS 2>/dev/null || true
    fi

    if et_have settings && [ -n "$_listener" ]; then
        _cur=$(settings get secure enabled_notification_listeners 2>/dev/null)
        case "$_cur" in
            *"$_listener"*) ;;
            *)
                if [ -z "$_cur" ] || [ "$_cur" = "null" ]; then
                    settings put secure enabled_notification_listeners "$_listener" 2>/dev/null || true
                else
                    settings put secure enabled_notification_listeners "${_cur}:${_listener}" 2>/dev/null || true
                fi
                ;;
        esac
    fi
    if et_have cmd && [ -n "$_listener" ]; then
        cmd notification allow_listener "$_listener" 2>/dev/null || true
    fi
    if et_have dumpsys; then
        dumpsys deviceidle whitelist "+$_pkg" >/dev/null 2>&1 || true
    fi
    if et_have am; then
        am set-standby-bucket "$_pkg" active 2>/dev/null || true
    fi
}

et_island_start_own() {
    et_island_invalidate
    if et_have am; then
        am start-foreground-service -a com.enrez.island.START -n "$ET_OWN_SERVICE" >/dev/null 2>&1 || true
    fi
    et_log INFO "EnreZ Island service start requested"
}

et_island_stop_own() {
    et_island_invalidate
    if et_have am; then
        am stopservice -n "$ET_OWN_SERVICE" >/dev/null 2>&1 || true
    fi
    et_log INFO "EnreZ Island service stop requested"
}

et_island_open_own() {
    if et_have monkey; then
        monkey -p "$ET_OWN_PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 && return 0
    fi
    if et_have am; then
        am start -n "$ET_OWN_ACTIVITY" >/dev/null 2>&1 || true
    fi
}

et_island_install_own() {
    et_island_invalidate
    [ -r "$ET_OWN_APK" ] || { et_die "bundled island APK missing: $ET_OWN_APK"; return 1; }
    et_have pm || { et_die "pm not available"; return 1; }
    pm install -r -g "$ET_OWN_APK" 2>/dev/null || pm install -r "$ET_OWN_APK" 2>/dev/null || true
    if ! et_island_installed "$ET_OWN_PKG"; then
        et_die "install failed; check that the package installer is available"
        return 1
    fi
    et_island_grant "$ET_OWN_PKG" "$ET_OWN_LISTENER"
    et_island_start_own
    et_log OK "EnreZ Island installed: $ET_OWN_PKG"
    printf 'Built-in island installed and started. Grant "Display over other apps" and\n'
    printf 'notification access if the system did not grant them automatically.\n'
    printf 'Open the app: et island open\n'
    printf 'Remove it: et island uninstall\n'
}

et_island_install_smart() {
    et_island_invalidate
    if et_island_installed "$ET_SMART_PKG"; then
        et_island_grant "$ET_SMART_PKG" "$ET_SMART_LISTENER"
        printf 'SmartIsland is already installed. Permissions refreshed.\n'
        return 0
    fi
    et_log INFO "downloading SmartIsland from GitHub releases"
    if ! et_http_get_file "$ET_SMART_URL" "$ET_SMART_TMP"; then
        et_die "download failed (no network or GitHub blocked)"
        return 1
    fi
    _sha=$(sha256sum "$ET_SMART_TMP" 2>/dev/null | awk '{print $1}')
    if [ "$_sha" != "$ET_SMART_SHA" ]; then
        et_log WARN "checksum mismatch: expected $ET_SMART_SHA got $_sha"
        printf 'Checksum mismatch. Refusing to install an unverified APK.\n'
        rm -f "$ET_SMART_TMP" 2>/dev/null
        return 1
    fi
    et_have pm || { et_die "pm not available"; return 1; }
    pm install -r -g "$ET_SMART_TMP" 2>/dev/null || pm install -r "$ET_SMART_TMP" 2>/dev/null || true
    if ! et_island_installed "$ET_SMART_PKG"; then
        et_die "install failed"
        return 1
    fi
    et_island_grant "$ET_SMART_PKG" "$ET_SMART_LISTENER"
    et_log OK "SmartIsland installed: $ET_SMART_PKG"
}

et_island_install() {
    _mode=${1:-enrez}
    case "$_mode" in
        enrez|own|default) et_island_install_own ;;
        smartisland|smart) et_island_install_smart ;;
        apk)
            _apk=${2:-}
            [ -r "$_apk" ] || { et_die "APK not found: $_apk"; return 1; }
            pm install -r -g "$_apk" 2>/dev/null || pm install -r "$_apk" 2>/dev/null || true
            printf 'APK install attempted: %s\n' "$_apk"
            ;;
        *)
            et_die "usage: et island install [enrez|smartisland|apk <path>]"
            return 1 ;;
    esac
}

et_island_uninstall_own() {
    et_island_invalidate
    et_island_stop_own
    if et_island_installed "$ET_OWN_PKG"; then
        pm uninstall "$ET_OWN_PKG" 2>/dev/null || true
    fi
    if et_island_installed "$ET_OWN_PKG"; then
        et_die "uninstall failed; remove com.enrez.island from Android settings"
        return 1
    fi
    if et_have settings; then
        _cur=$(settings get secure enabled_notification_listeners 2>/dev/null)
        case "$_cur" in
            *"$ET_OWN_LISTENER"*)
                _new=$(printf '%s' "$_cur" | tr ':' '\n' | grep -v -F "$ET_OWN_LISTENER" | awk 'NR==1{printf "%s",$0; next}{printf ":%s",$0}')
                [ -n "$_new" ] && settings put secure enabled_notification_listeners "$_new" 2>/dev/null || true
                ;;
        esac
    fi
    printf 'EnreZ Island removed.\n'
}

et_island_uninstall_smart() {
    et_island_invalidate
    if ! et_island_installed "$ET_SMART_PKG"; then
        printf 'SmartIsland is not installed.\n'
        return 0
    fi
    pm uninstall "$ET_SMART_PKG" 2>/dev/null || true
    rm -f "$ET_SMART_TMP" 2>/dev/null || true
    printf 'SmartIsland removed.\n'
}

et_island_uninstall() {
    _mode=${1:-enrez}
    case "$_mode" in
        enrez|own|default) et_island_uninstall_own ;;
        smartisland|smart) et_island_uninstall_smart ;;
        all) et_island_uninstall_own; et_island_uninstall_smart ;;
        *) et_die "usage: et island uninstall [enrez|smartisland|all]" ;;
    esac
}

et_island_open() {
    _mode=${1:-enrez}
    case "$_mode" in
        smartisland|smart)
            if et_have monkey; then
                monkey -p "$ET_SMART_PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 && return 0
            fi
            if et_have am; then
                am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER "$ET_SMART_PKG" >/dev/null 2>&1 || true
            fi
            ;;
        *) et_island_open_own ;;
    esac
}

et_island_invalidate() {
    rm -f "$ET_ISLAND_STATUS_CACHE" "$ET_ISLAND_STATUS_AT" 2>/dev/null || true
}

et_island_status() {
    _now=$(date +%s 2>/dev/null || printf '0')
    _at=$(cat "$ET_ISLAND_STATUS_AT" 2>/dev/null || printf '0')
    if [ -r "$ET_ISLAND_STATUS_CACHE" ] && et_is_number "${_now:-}" && et_is_number "${_at:-}" &&
        [ $((_now - _at)) -le 60 ]; then
        cat "$ET_ISLAND_STATUS_CACHE"
        return 0
    fi
    et_mkdirs
    _status_tmp="$ET_ISLAND_STATUS_CACHE.tmp"
    {
    if et_island_installed "$ET_OWN_PKG"; then
        printf 'own=yes package=%s version=%s\n' "$ET_OWN_PKG" "$(et_island_version "$ET_OWN_PKG")"
        _nl=$(settings get secure enabled_notification_listeners 2>/dev/null)
        case "$_nl" in *"$ET_OWN_LISTENER"*) printf 'own_notification_listener=granted\n' ;; *) printf 'own_notification_listener=missing\n' ;; esac
        if et_have pidof; then
            _pid=$(pidof "$ET_OWN_PKG" 2>/dev/null)
            [ -n "$_pid" ] && printf 'own_running=yes pid=%s\n' "$_pid" || printf 'own_running=no\n'
        fi
    else
        printf 'own=no\n'
    fi
    if et_island_installed "$ET_SMART_PKG"; then
        printf 'smartisland=yes package=%s version=%s\n' "$ET_SMART_PKG" "$(et_island_version "$ET_SMART_PKG")"
    else
        printf 'smartisland=no\n'
    fi
    } >"$_status_tmp" 2>/dev/null || true
    mv "$_status_tmp" "$ET_ISLAND_STATUS_CACHE" 2>/dev/null || true
    printf '%s\n' "${_now:-0}" >"$ET_ISLAND_STATUS_AT" 2>/dev/null || true
    cat "$ET_ISLAND_STATUS_CACHE" 2>/dev/null || true
}

case "${1:-status}" in
    install) et_island_install "${2:-enrez}" "${3:-}" ;;
    start) et_island_start_own ;;
    stop) et_island_stop_own ;;
    open) et_island_open "${2:-enrez}" ;;
    uninstall) et_island_uninstall "${2:-enrez}" ;;
    status) et_island_status ;;
    grant) et_island_grant "${2:-$ET_OWN_PKG}" "${3:-$ET_OWN_LISTENER}" ;;
    *) et_die "usage: et island [install|start|stop|open|uninstall|status|grant]" ;;
esac
