#!/system/bin/sh
# CPU frequency / governor control.
# shellcheck shell=sh
set -u

_BIN=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
# shellcheck source=et-common.sh
. "${_BIN}/et-common.sh"

et_cpu_key() {
    printf '%s' "$1" | sed 's|/sys/devices/system/cpu/||; s|/|_|g'
}

et_cpu_save_originals() {
    for _d in $(et_cpu_dirs); do
        _k=$(et_cpu_key "$_d")
        et_state_has "cpu.${_k}.gov" && continue
        et_state_set "cpu.${_k}.gov" "$(et_read "${_d}/scaling_governor" '')"
        et_state_set "cpu.${_k}.min" "$(et_read "${_d}/scaling_min_freq" '')"
        et_state_set "cpu.${_k}.max" "$(et_read "${_d}/scaling_max_freq" '')"
        et_state_set "cpu.${_k}.dir" "$_d"
    done
    if [ -r "$(et_p /proc/ppm/policy/hard_userlimit_max_cpu_freq)" ] && ! et_state_has ppm.max; then
        cat "$(et_p /proc/ppm/policy/hard_userlimit_max_cpu_freq)" >"${ET_STATE}/ppm.max" 2>/dev/null || true
        cat "$(et_p /proc/ppm/policy/hard_userlimit_min_cpu_freq)" >"${ET_STATE}/ppm.min" 2>/dev/null || true
    fi
}

et_cpu_ppm_apply() {
    _cap=$1
    _idx=0
    [ -r "$(et_p /proc/ppm/policy/hard_userlimit_max_cpu_freq)" ] || return 0
    for _d in $(et_cpu_dirs); do
        _max=$(et_read "${_d}/cpuinfo_max_freq" '0')
        _min=$(et_read "${_d}/cpuinfo_min_freq" '0')
        _target=$(et_pct_to_freq "$_d" "$_cap")
        et_is_number "$_target" && [ "$_target" -gt 0 ] || _target=$_max
        et_safe_write "${_idx} ${_target}" /proc/ppm/policy/hard_userlimit_max_cpu_freq "ppm max c${_idx}"
        et_safe_write "${_idx} ${_min}" /proc/ppm/policy/hard_userlimit_min_cpu_freq "ppm min c${_idx}"
        _idx=$((_idx + 1))
    done
}

et_cpu_apply() {
    _profile=${1:-${PROFILE:-smart}}
    _state=${2:-normal}
    et_config_load
    et_cpu_save_originals

    _cap=$(et_profile_caps "$_profile" "$_state")
    case "$_profile" in
        performance) _want=performance ;;
        battery) _want=powersave ;;
        *) [ "$_cap" -ge 100 ] && _want=performance || _want=balanced ;;
    esac
    [ "$_state" = "idle" ] && _want=powersave
    [ "$_state" = "game" ] && [ "$_cap" -ge 100 ] && _want=performance

    et_log INFO "cpu: profile=${_profile} state=${_state} cap=${_cap}% want=${_want}"

    for _d in $(et_cpu_dirs); do
        _max=$(et_read "${_d}/cpuinfo_max_freq" '0')
        _min=$(et_read "${_d}/cpuinfo_min_freq" '0')
        et_is_number "$_max" && [ "$_max" -gt 0 ] || continue
        et_is_number "$_min" || _min=0

        _target=$(et_pct_to_freq "$_d" "$_cap")
        et_is_number "${_target:-}" && [ "$_target" -gt 0 ] || _target=$_max
        _target=$(et_clamp "$_target" "$_min" "$_max")

        _gov=$(et_best_governor "$_d" "$_want")
        [ -n "$_gov" ] || _gov=$(et_read "${_d}/scaling_governor" '')

        _set_min=$_min
        if [ "$_want" = "performance" ]; then
            _target=$_max
            _set_min=$_max
        fi

        # max first, then min, then governor: works even when min==max
        et_safe_write "$_target" "${_d}/scaling_max_freq" "$(basename "$_d") max"
        et_safe_write "$_set_min" "${_d}/scaling_min_freq" "$(basename "$_d") min"
        [ -n "$_gov" ] && et_safe_write "$_gov" "${_d}/scaling_governor" "$(basename "$_d") gov"

        case "$_gov" in
            interactive)
                et_safe_write "$_target" "${_d}/interactive/hispeed_freq" "interactive hispeed"
                et_safe_write 90 "${_d}/interactive/go_hispeed_load" "interactive load"
                ;;
            schedutil)
                et_safe_write 2000 "${_d}/schedutil/rate_limit_us" "schedutil rate" || true
                ;;
        esac
    done

    et_cpu_ppm_apply "$_cap"
    et_state_set "cpu.cap" "$_cap"
    et_state_set "cpu.profile" "$_profile"
    et_state_set "cpu.state" "$_state"
    return 0
}

et_cpu_restore() {
    et_log INFO "cpu: restoring originals"
    for _f in "${ET_STATE}"/cpu.*.gov; do
        [ -f "$_f" ] || continue
        _k=$(basename "$_f" .gov)
        _k=${_k#cpu.}
        _d=$(et_state_get "cpu.${_k}.dir" '')
        [ -n "$_d" ] || continue
        _gov=$(et_state_get "cpu.${_k}.gov" '')
        _min=$(et_state_get "cpu.${_k}.min" '')
        _max=$(et_state_get "cpu.${_k}.max" '')
        [ -n "$_max" ] && et_safe_write "$_max" "${_d}/scaling_max_freq" "restore max"
        [ -n "$_min" ] && et_safe_write "$_min" "${_d}/scaling_min_freq" "restore min"
        [ -n "$_gov" ] && et_safe_write "$_gov" "${_d}/scaling_governor" "restore gov"
        rm -f "${ET_STATE}/cpu.${_k}.gov" "${ET_STATE}/cpu.${_k}.min" \
              "${ET_STATE}/cpu.${_k}.max" "${ET_STATE}/cpu.${_k}.dir" 2>/dev/null || true
    done
    if [ -f "${ET_STATE}/ppm.max" ] && [ -r "$(et_p /proc/ppm/policy/hard_userlimit_max_cpu_freq)" ]; then
        while IFS= read -r _line; do
            [ -n "$_line" ] && et_safe_write "$_line" /proc/ppm/policy/hard_userlimit_max_cpu_freq "restore ppm max"
        done <"${ET_STATE}/ppm.max"
        while IFS= read -r _line; do
            [ -n "$_line" ] && et_safe_write "$_line" /proc/ppm/policy/hard_userlimit_min_cpu_freq "restore ppm min"
        done <"${ET_STATE}/ppm.min"
        rm -f "${ET_STATE}/ppm.max" "${ET_STATE}/ppm.min" 2>/dev/null || true
    fi
    rm -f "${ET_STATE}/cpu.cap" "${ET_STATE}/cpu.profile" "${ET_STATE}/cpu.state" 2>/dev/null || true
}

et_cpu_status() {
    _cap=$(et_state_get cpu.cap '?')
    printf 'profile=%s state=%s cap=%s%%\n' \
        "$(et_state_get cpu.profile '?')" "$(et_state_get cpu.state '?')" "$_cap"
    for _d in $(et_cpu_dirs); do
        printf '%s gov=%s min=%s max=%s cur=%s\n' "$_d" \
            "$(et_read "${_d}/scaling_governor" '?')" \
            "$(et_read "${_d}/scaling_min_freq" '?')" \
            "$(et_read "${_d}/scaling_max_freq" '?')" \
            "$(et_read "${_d}/scaling_cur_freq" '?')"
    done
}

case "${1:-status}" in
    apply) et_cpu_apply "${2:-}" "${3:-normal}" ;;
    restore) et_cpu_restore ;;
    status) et_cpu_status ;;
    *) et_die "unknown cpu command: $1" ;;
esac
