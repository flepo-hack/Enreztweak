#!/system/bin/sh
# Thermal reporting and the opt-in relax mode.
#
# Relax mode does NOT touch vendor trip points. It only raises the module's own
# backoff thresholds, so the vendor's thermal driver remains the final authority.
# shellcheck shell=sh
set -u

_BIN=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
# shellcheck source=et-common.sh
. "${_BIN}/et-common.sh"

et_thermal_status() {
    et_config_load
    printf 'guard=%s limit=%sC emergency=%sC relax=%s\n' \
        "$THERMAL_GUARD" "$THERMAL_LIMIT_C" "$THERMAL_EMERGENCY_C" "$THERMAL_UNLOCK"
    printf 'max_temp=%sC\n' "$(et_temp_max)"
    for _z in $(et_p /sys/class/thermal)/thermal_zone*; do
        [ -r "$_z/temp" ] || continue
        _t=$(cat "$_z/temp" 2>/dev/null)
        et_is_number "${_t:-}" || continue
        [ "$_t" -gt 1000 ] && _t=$((_t / 1000))
        _type=$(cat "$_z/type" 2>/dev/null || printf '?')
        printf '%s|%s|%s\n' "$(basename "$_z")" "$_type" "$_t"
    done
}

et_thermal_relax() {
    _mode=${1:-status}
    et_config_load
    case "$_mode" in
        on)
            if [ "${2:-}" != "--yes" ]; then
                printf 'This raises the module backoff to 85 C (emergency 92 C).\n'
                printf 'Vendor thermal trips are not changed. The phone will run hotter.\n'
                printf 'Type YES to continue: '
                read -r _ans
                [ "$_ans" = "YES" ] || { printf 'Cancelled.\n'; return 1; }
            fi
            et_config_set THERMAL_LIMIT_C 85
            et_config_set THERMAL_EMERGENCY_C 92
            et_config_set THERMAL_UNLOCK 1
            printf 'Thermal relax on: backoff 85 C, emergency 92 C. Vendor trips untouched.\n'
            ;;
        off)
            et_config_set THERMAL_LIMIT_C 78
            et_config_set THERMAL_EMERGENCY_C 85
            et_config_set THERMAL_UNLOCK 0
            printf 'Thermal relax off: backoff 78 C, emergency 85 C.\n'
            ;;
        status)
            et_thermal_status
            ;;
        *)
            printf 'usage: et thermal [status|relax on|off]\n'
            return 1
            ;;
    esac
}

case "${1:-status}" in
    status) et_thermal_status ;;
    relax) et_thermal_relax "${2:-status}" "${3:-}" ;;
    *) et_thermal_relax "$@" ;;
esac
