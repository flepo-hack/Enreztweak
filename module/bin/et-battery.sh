#!/system/bin/sh
# Battery-friendly settings. Conservative by design.
# shellcheck shell=sh
set -u

_BIN=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
# shellcheck source=et-common.sh
. "${_BIN}/et-common.sh"

et_bat_get() {
    # $1 = namespace, $2 = key
    if et_have settings; then
        settings get "$1" "$2" 2>/dev/null
    else
        printf 'null'
    fi
}

et_bat_put() {
    # $1 = namespace, $2 = key, $3 = value
    if et_have settings; then
        settings put "$1" "$2" "$3" 2>/dev/null || true
    fi
}

et_bat_save() {
    _ns=$1
    _key=$2
    _id="${_ns}.${_key}"
    et_state_has "bat.${_id}.val" && return 0
    et_state_set "bat.${_id}.val" "$(et_bat_get "$_ns" "$_key")"
}

et_bat_apply() {
    _profile=${1:-${PROFILE:-smart}}
    _state=${2:-normal}
    et_config_load

    if [ "${BATTERY_PROFILE}" != "auto" ]; then
        case "${BATTERY_PROFILE}" in
            aggressive|balanced|off) _profile=$BATTERY_PROFILE ;;
        esac
    fi

    _aggressive=0
    case "$_profile" in
        battery) _aggressive=1 ;;
        smart|balanced) [ "$_state" = "idle" ] && _aggressive=1 ;;
    esac
    [ "${BATTERY_PROFILE}" = "aggressive" ] && _aggressive=1
    [ "${BATTERY_PROFILE}" = "off" ] && _aggressive=0

    et_log INFO "battery: profile=${_profile} state=${_state} aggressive=${_aggressive}"

    for _k in adaptive_battery_management_enabled wifi_scan_always_enabled ble_scan_always_enabled app_standby_enabled; do
        et_bat_save global "$_k"
    done

    if [ "$_aggressive" = 1 ]; then
        et_bat_put global adaptive_battery_management_enabled 1
        et_bat_put global wifi_scan_always_enabled 0
        et_bat_put global ble_scan_always_enabled 0
        et_bat_put global app_standby_enabled 1
        if et_have cmd; then
            cmd deviceidle enable 2>/dev/null || true
        fi
        et_safe_write teo /sys/devices/system/cpu/cpuidle/current_governor "cpuidle teo" || true
    else
        et_bat_put global adaptive_battery_management_enabled 1
        et_bat_put global wifi_scan_always_enabled 0
        et_bat_put global ble_scan_always_enabled 0
        et_bat_put global app_standby_enabled 1
        et_safe_write menu /sys/devices/system/cpu/cpuidle/current_governor "cpuidle menu" || true
    fi

    et_state_set "bat.profile" "$_profile"
    et_state_set "bat.state" "$_state"
    et_state_set "bat.aggressive" "$_aggressive"
}

et_bat_restore() {
    et_log INFO "battery: restoring settings"
    for _f in "${ET_STATE}"/bat.*.val; do
        [ -f "$_f" ] || continue
        _id=$(basename "$_f" .val)
        _id=${_id#bat.}
        _ns=${_id%%.*}
        _key=${_id#*.}
        _val=$(et_state_get "bat.${_id}.val" '')
        case "$_val" in
            ''|null) et_have settings && settings delete "$_ns" "$_key" 2>/dev/null || true ;;
            *) et_bat_put "$_ns" "$_key" "$_val" ;;
        esac
        rm -f "${ET_STATE}/bat.${_id}.val" 2>/dev/null || true
    done
    rm -f "${ET_STATE}/bat.profile" "${ET_STATE}/bat.state" "${ET_STATE}/bat.aggressive" 2>/dev/null || true
}

et_bat_status() {
    _cap=$(et_battery_pct)
    _temp=$(et_temp_max)
    _health=$(et_read /sys/class/power_supply/battery/health '?')
    _cycles=$(et_read /sys/class/power_supply/battery/cycle_count '?')
    _full=$(et_read /sys/class/power_supply/battery/charge_full '0')
    _design=$(et_read /sys/class/power_supply/battery/charge_full_design '0')
    _status=$(et_read /sys/class/power_supply/battery/status '?')
    printf 'level=%s%% status=%s temp=%sC health=%s cycles=%s\n' "$_cap" "$_status" "$_temp" "$_health" "$_cycles"
    if et_is_number "${_full:-}" && et_is_number "${_design:-}" && [ "$_design" -gt 0 ]; then
        awk -v f="$_full" -v d="$_design" 'BEGIN { printf "capacity_health=%.1f%%\n", 100.0*f/d }'
    fi
    printf 'profile=%s state=%s aggressive=%s\n' \
        "$(et_state_get bat.profile '?')" "$(et_state_get bat.state '?')" "$(et_state_get bat.aggressive '?')"
    if et_have dumpsys; then
        _doze=$(dumpsys deviceidle 2>/dev/null | grep -m1 -E 'mState=|state:' | sed 's/^[[:space:]]*//')
        [ -n "$_doze" ] && printf 'doze: %s\n' "$_doze"
    fi
}

case "${1:-status}" in
    apply) et_bat_apply "${2:-}" "${3:-normal}" ;;
    restore) et_bat_restore ;;
    status) et_bat_status ;;
    *) et_die "unknown battery command: $1" ;;
esac
