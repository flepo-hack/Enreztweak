#!/system/bin/sh
# Dynamic Island installer. Installs the open-source SmartIsland app and grants
# the permissions it needs. Nothing here is bundled in the module ZIP.
# shellcheck shell=sh
set -u

_BIN=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
# shellcheck source=et-common.sh
. "${_BIN}/et-common.sh"

ET_ISLAND_PKG="com.agupta07505.smartisland"
ET_ISLAND_LISTENER="${ET_ISLAND_PKG}/${ET_ISLAND_PKG}.service.SmartIslandNotificationListenerService"
ET_ISLAND_URL="https://github.com/agupta07505/SmartIsland/releases/download/v7.6.0/SmartIsland-v7.6.0.apk"
ET_ISLAND_SHA="1b2cfc235eb1bcb7f49400b9b14f3fb5d373a7858652d26e7c97b694acf0c52e"
ET_ISLAND_TMP="${ET_ROOT:-}/data/local/tmp/SmartIsland.apk"

et_island_installed() {
    et_have pm || return 1
    _p=$(pm path "$ET_ISLAND_PKG" 2>/dev/null)
    [ -n "$_p" ]
}

et_island_grant() {
    _pkg=$1
    if et_have appops; then
        appops set "$_pkg" SYSTEM_ALERT_WINDOW allow 2>/dev/null || true
        appops set "$_pkg" RUN_IN_BACKGROUND allow 2>/dev/null || true
        appops set "$_pkg" RUN_ANY_IN_BACKGROUND allow 2>/dev/null || true
    elif et_have cmd; then
        cmd appops set "$_pkg" SYSTEM_ALERT_WINDOW allow 2>/dev/null || true
        cmd appops set "$_pkg" RUN_IN_BACKGROUND allow 2>/dev/null || true
        cmd appops set "$_pkg" RUN_ANY_IN_BACKGROUND allow 2>/dev/null || true
    fi

    if et_have settings; then
        _cur=$(settings get secure enabled_notification_listeners 2>/dev/null)
        case "$_cur" in
            *"$ET_ISLAND_LISTENER"*) ;;
            *)
                if [ -z "$_cur" ] || [ "$_cur" = "null" ]; then
                    settings put secure enabled_notification_listeners "$ET_ISLAND_LISTENER" 2>/dev/null || true
                else
                    settings put secure enabled_notification_listeners "${_cur}:${ET_ISLAND_LISTENER}" 2>/dev/null || true
                fi
                ;;
        esac
    fi
    if et_have cmd; then
        cmd notification allow_listener "$ET_ISLAND_LISTENER" 2>/dev/null || true
    fi
    if et_have dumpsys; then
        dumpsys deviceidle whitelist "+$_pkg" >/dev/null 2>&1 || true
    fi
    if et_have am; then
        am set-standby-bucket "$_pkg" active 2>/dev/null || true
    fi
}

et_island_install_apk() {
    _apk=$1
    [ -r "$_apk" ] || { et_die "APK not found: $_apk"; return 1; }
    if et_have pm; then
        pm install -r -g "$_apk" 2>/dev/null || pm install -r "$_apk" 2>/dev/null || true
    else
        et_die "pm not available"
        return 1
    fi
    if et_island_installed; then
        et_island_grant "$ET_ISLAND_PKG"
        et_log OK "Dynamic Island installed: $ET_ISLAND_PKG"
        printf 'Installed. Open it once and allow notifications.\n'
        et_island_open
        return 0
    fi
    et_die "install failed; check that unknown sources / package installer is available"
    return 1
}

et_island_download() {
    _out=$1
    et_log INFO "downloading SmartIsland from GitHub releases"
    if ! et_http_get_file "$ET_ISLAND_URL" "$_out"; then
        et_die "download failed (no network or GitHub blocked)"
        return 1
    fi
    _sha=$(sha256sum "$_out" 2>/dev/null | awk '{print $1}')
    if [ -z "$_sha" ]; then
        _sha=$(sha256sum "$_out" 2>/dev/null | cut -d' ' -f1)
    fi
    if [ "$_sha" != "$ET_ISLAND_SHA" ]; then
        et_log WARN "checksum mismatch: expected $ET_ISLAND_SHA got $_sha"
        printf 'Checksum mismatch. Refusing to install an unverified APK.\n'
        printf 'If this is a new release, update ET_ISLAND_SHA in et-island.sh.\n'
        rm -f "$_out" 2>/dev/null
        return 1
    fi
    et_log OK "checksum verified"
    return 0
}

et_island_install() {
    _mode=${1:-smartisland}
    case "$_mode" in
        smartisland|default)
            if et_island_installed; then
                et_island_grant "$ET_ISLAND_PKG"
                printf 'SmartIsland is already installed. Permissions refreshed.\n'
                return 0
            fi
            et_island_download "$ET_ISLAND_TMP" || return 1
            et_island_install_apk "$ET_ISLAND_TMP"
            ;;
        apk)
            et_island_install_apk "${2:-}"
            ;;
        *)
            et_die "usage: et island install [smartisland|apk <path>]"
            return 1 ;;
    esac
}

et_island_open() {
    if et_have monkey; then
        monkey -p "$ET_ISLAND_PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 && return 0
    fi
    if et_have am; then
        am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER "$ET_ISLAND_PKG" >/dev/null 2>&1 || true
    fi
}

et_island_uninstall() {
    if ! et_island_installed; then
        printf 'SmartIsland is not installed.\n'
        return 0
    fi
    if et_have pm; then
        pm uninstall "$ET_ISLAND_PKG" 2>/dev/null || true
    fi
    rm -f "$ET_ISLAND_TMP" 2>/dev/null || true
    printf 'SmartIsland removed.\n'
}

et_island_status() {
    if et_island_installed; then
        printf 'installed=yes package=%s\n' "$ET_ISLAND_PKG"
        printf 'version=%s\n' "$(dumpsys package "$ET_ISLAND_PKG" 2>/dev/null | grep -m1 versionName | sed 's/.*versionName=//')"
        _nl=$(settings get secure enabled_notification_listeners 2>/dev/null)
        case "$_nl" in *"$ET_ISLAND_LISTENER"*) printf 'notification_listener=granted\n' ;; *) printf 'notification_listener=missing\n' ;; esac
    else
        printf 'installed=no\n'
    fi
}

case "${1:-status}" in
    install) et_island_install "${2:-smartisland}" "${3:-}" ;;
    open) et_island_open ;;
    uninstall) et_island_uninstall ;;
    status) et_island_status ;;
    grant) et_island_grant "$ET_ISLAND_PKG" ;;
    *) et_die "unknown island command: $1" ;;
esac
