#!/system/bin/sh
# Smart-profile daemon. One small shell loop; no binary, no wake lock.
# shellcheck shell=sh
set -u

_BIN=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
# shellcheck source=et-common.sh
. "${_BIN}/et-common.sh"

ET_PID="${ET_DATA}/daemon.pid"
ET_STOP="${ET_DATA}/stop"
ET_THERMAL_HOLD="${ET_DATA}/thermal_hold"
ET_DEMAND_HITS="${ET_DATA}/demand.hits"
ET_DEMAND_HOLD="${ET_DATA}/demand.hold"
ET_INTERVAL=${ET_INTERVAL:-10}

et_daemon_demand() {
    [ "${DEMAND_DETECT:-1}" = "1" ] || return 1
    _busy=$(et_cpu_busy_pct 2>/dev/null || et_load_pct)
    _load=$(et_load_pct)
    _metric=$_busy
    [ "${_load:-0}" -gt "$_metric" ] && _metric=$_load
    _hits=$(cat "$ET_DEMAND_HITS" 2>/dev/null || printf '0')
    case "$_hits" in ''|*[!0-9]*) _hits=0 ;; esac
    _now=$(date +%s 2>/dev/null || printf '0')
    case "$_now" in ''|*[!0-9]*) _now=0 ;; esac
    _hold=$(cat "$ET_DEMAND_HOLD" 2>/dev/null || printf '0')
    case "$_hold" in ''|*[!0-9]*) _hold=0 ;; esac
    _max=${DEMAND_HITS:-3}
    if [ "$_metric" -ge "${DEMAND_LOAD_PCT:-75}" ]; then
        # Jump to 100% on the first demanding sample, then keep it for a
        # cooldown so the cap does not bounce between 85% and 100%.
        _hits=$_max
        printf '%s\n' "$((_now + ${DEMAND_HOLD_SEC:-20}))" >"$ET_DEMAND_HOLD" 2>/dev/null || true
    elif [ "$_metric" -le "${DEMAND_EXIT_PCT:-45}" ]; then
        if [ "$_now" -ge "$_hold" ]; then
            _hits=$((_hits - 1))
            [ "$_hits" -lt 0 ] && _hits=0
        fi
    fi
    printf '%s\n' "$_hits" >"$ET_DEMAND_HITS" 2>/dev/null || true
    [ "$_hits" -ge "$_max" ]
}

et_daemon_state() {
    et_config_load
    if ! et_screen_on; then
        printf 'idle'
        return
    fi
    if et_daemon_demand; then
        printf 'demand'
        return
    fi
    _fg=$(et_foreground_package)
    # Optional explicit game list. Demand detection above is the default.
    if [ "${GAME_DETECT:-0}" = "1" ] && [ -n "$_fg" ] && et_is_game "$_fg"; then
        printf 'game'
        return
    fi
    # The launcher is the home screen, not a foreground workload.
    if [ -n "$_fg" ] && et_have cmd; then
        _home=$(cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME 2>/dev/null | tail -n 1 | sed 's/.* //' | cut -d/ -f1)
        [ -n "$_home" ] && [ "$_home" = "$_fg" ] && _fg=""
    fi
    _load=$(et_load_pct)
    if [ -z "$_fg" ] && [ "$_load" -lt "${IDLE_THRESHOLD:-8}" ]; then
        printf 'idle'
        return
    fi
    printf 'normal'
}

et_daemon_apply() {
    _profile=$1
    _state=$2
    sh "${_BIN}/et-cpu.sh" apply "$_profile" "$_state"
    sh "${_BIN}/et-gpu.sh" apply "$_profile" "$_state"
    sh "${_BIN}/et-ram.sh" apply "$_profile" "$_state"
    sh "${_BIN}/et-battery.sh" apply "$_profile" "$_state"
    _cap=$(et_profile_caps "$_profile" "$_state")
    et_state_set "effective.profile" "$_profile"
    et_state_set "effective.state" "$_state"
    et_state_set "effective.cap" "$_cap"
    _desc=$(et_module_desc "$_profile" "$_state" "$_cap")
    printf '%s\n' "$_desc" >"$ET_STATUS" 2>/dev/null || true
    et_update_module_prop "$_desc"
}

et_daemon_thermal() {
    [ "${THERMAL_GUARD}" = "1" ] || return 1
    _t=$(et_temp_max)
    [ "$_t" -gt 0 ] || return 1
    if [ "$_t" -ge "${THERMAL_EMERGENCY_C:-85}" ]; then
        et_log WARN "thermal emergency: ${_t}C — restoring stock values"
        et_restore_all
        : >"$ET_THERMAL_HOLD"
        et_state_set "effective.state" "emergency"
        et_state_set "effective.cap" "0"
        printf 'emergency %sC\n' "$_t" >"$ET_STATUS" 2>/dev/null || true
        et_update_module_prop "thermal emergency ${_t}C — stock values restored"
        return 0
    fi
    if [ -f "$ET_THERMAL_HOLD" ]; then
        if [ "$_t" -gt "$((${THERMAL_LIMIT_C:-78} - 5))" ]; then
            et_log WARN "thermal hold: ${_t}C"
            et_state_set "effective.state" "thermal-hold"
            et_state_set "effective.cap" "0"
            return 0
        fi
        rm -f "$ET_THERMAL_HOLD" 2>/dev/null || true
        et_log INFO "thermal hold released at ${_t}C"
    fi
    if [ "$_t" -ge "${THERMAL_LIMIT_C:-78}" ]; then
        et_log WARN "thermal limit: ${_t}C — stepping down"
        sh "${_BIN}/et-cpu.sh" apply battery idle
        sh "${_BIN}/et-gpu.sh" apply battery idle
        et_state_set "effective.state" "thermal"
        et_state_set "effective.cap" "30"
        _desc="thermal ${_t}C — capped"
        printf '%s\n' "$_desc" >"$ET_STATUS" 2>/dev/null || true
        et_update_module_prop "$_desc"
        return 0
    fi
    return 1
}

et_daemon_once() {
    et_config_load
    [ "${ENABLED}" = "1" ] || return 0
    if et_daemon_thermal; then
        return 0
    fi
    case "$PROFILE" in
        smart|balanced|gaming|custom)
            if [ "${AUTO_SWITCH}" = "1" ]; then _state=$(et_daemon_state); else _state=normal; fi ;;
        performance) _state=game ;;
        battery) _state=idle ;;
        *) _state=normal ;;
    esac
    et_daemon_apply "$PROFILE" "$_state"
}

et_daemon_loop() {
    et_mkdirs
    printf '%s\n' "$$" >"$ET_PID" 2>/dev/null || true
    rm -f "$ET_STOP" 2>/dev/null || true
    et_config_load
    et_log INFO "daemon started pid=$$ profile=${PROFILE} interval=${ET_INTERVAL}s"

    _last=""
    while :; do
        [ -f "$ET_STOP" ] && { et_log INFO "daemon stop requested"; break; }
        et_config_load
        [ "${ENABLED:-1}" = "1" ] || { et_log INFO "module disabled in config; daemon exiting"; break; }

        if et_daemon_thermal; then
            sleep 15
            continue
        fi

        case "$PROFILE" in
            smart|balanced|gaming)
                if [ "${AUTO_SWITCH}" = "1" ]; then
                    _state=$(et_daemon_state)
                else
                    _state=normal
                fi
                ;;
            performance) _state=game ;;
            battery) _state=idle ;;
            custom)
                if [ "${AUTO_SWITCH}" = "1" ]; then _state=$(et_daemon_state); else _state=normal; fi
                ;;
            *) _state=normal ;;
        esac

        _key="${PROFILE}:${_state}"
        if [ "$_key" != "$_last" ]; then
            et_log INFO "profile change: ${_key}"
            et_daemon_apply "$PROFILE" "$_state"
            _last=$_key
        else
            _cap=$(et_profile_caps "$PROFILE" "$_state")
            et_state_set "effective.profile" "$PROFILE"
            et_state_set "effective.state" "$_state"
            et_state_set "effective.cap" "$_cap"
            et_write_public_status
        fi

        sleep "$ET_INTERVAL"
    done

    rm -f "$ET_PID" 2>/dev/null || true
    et_log INFO "daemon stopped"
}

et_daemon_start() {
    if [ "${ET_NO_DAEMON:-0}" = "1" ]; then
        printf 'daemon start skipped (ET_NO_DAEMON=1)\n'
        return 0
    fi
    if [ -f "$ET_PID" ]; then
        _old=$(cat "$ET_PID" 2>/dev/null)
        if [ -n "$_old" ] && kill -0 "$_old" 2>/dev/null; then
            printf 'daemon already running (pid %s)\n' "$_old"
            return 0
        fi
    fi
    rm -f "$ET_STOP" 2>/dev/null || true
    et_mkdirs
    nohup sh "$0" loop >/dev/null 2>&1 &
    printf 'daemon started\n'
}

et_daemon_stop() {
    : >"$ET_STOP"
    if [ -f "$ET_PID" ]; then
        _p=$(cat "$ET_PID" 2>/dev/null)
        [ -n "$_p" ] && kill "$_p" 2>/dev/null || true
    fi
    rm -f "$ET_PID" 2>/dev/null || true
    printf 'daemon stopped\n'
}

et_daemon_status() {
    if [ -f "$ET_PID" ] && kill -0 "$(cat "$ET_PID" 2>/dev/null)" 2>/dev/null; then
        printf 'running pid=%s profile=%s state=%s cap=%s%%\n' \
            "$(cat "$ET_PID")" "$(et_state_get effective.profile '?')" \
            "$(et_state_get effective.state '?')" "$(et_state_get effective.cap '?')"
    else
        printf 'stopped\n'
    fi
}

case "${1:-status}" in
    loop) et_daemon_loop ;;
    once) et_daemon_once ;;
    start) et_daemon_start ;;
    stop) et_daemon_stop ;;
    status) et_daemon_status ;;
    state) et_daemon_state ;;
    *) et_die "unknown daemon command: $1" ;;
esac
