#!/system/bin/sh
# GPU frequency / power-level control for Adreno, Mali, MediaTek and generic devfreq.
# shellcheck shell=sh
set -u

_BIN=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
# shellcheck source=et-common.sh
. "${_BIN}/et-common.sh"

ET_VULKAN_FLAG="${ET_DATA}/vulkan.on"

et_gpu_lowest_freq() {
    _d=$1
    _a=$(et_read "${_d}/available_frequencies" '')
    [ -n "$_a" ] || _a=$(et_read "${_d}/scaling_available_frequencies" '')
    _v=$(printf '%s\n' "$_a" | tr ' ' '\n' | grep -E '^[0-9]+$' | sort -n | head -n 1)
    [ -n "$_v" ] && printf '%s' "$_v" || et_read "${_d}/min_freq" '0'
}

et_gpu_highest_freq() {
    _d=$1
    _a=$(et_read "${_d}/available_frequencies" '')
    [ -n "$_a" ] || _a=$(et_read "${_d}/scaling_available_frequencies" '')
    _v=$(printf '%s\n' "$_a" | tr ' ' '\n' | grep -E '^[0-9]+$' | sort -n | tail -n 1)
    [ -n "$_v" ] && printf '%s' "$_v" || et_read "${_d}/max_freq" '0'
}

et_gpu_key() {
    printf '%s' "$1" | sed 's|/sys/||; s|/proc/||; s|/|_|g'
}

et_gpu_save() {
    _node=$1
    _k=$(et_gpu_key "$_node")
    [ -e "$(et_p "$_node")" ] || return 0
    et_state_has "gpu.${_k}.val" && return 0
    et_state_set "gpu.${_k}.val" "$(et_read "$_node" '')"
    et_state_set "gpu.${_k}.node" "$_node"
}

et_gpu_save_all() {
    for _n in \
        /sys/class/kgsl/kgsl-3d0/devfreq/governor \
        /sys/class/kgsl/kgsl-3d0/devfreq/min_freq \
        /sys/class/kgsl/kgsl-3d0/devfreq/max_freq \
        /sys/class/kgsl/kgsl-3d0/min_pwrlevel \
        /sys/class/kgsl/kgsl-3d0/max_pwrlevel \
        /sys/class/kgsl/kgsl-3d0/force_clk_on \
        /sys/class/kgsl/kgsl-3d0/bus_split \
        /sys/class/kgsl/kgsl-3d0/idle_timer \
        /sys/class/misc/mali0/device/dvfs_governor \
        /sys/class/misc/mali0/device/power_policy \
        /proc/gpufreq/gpufreq_opp_freq \
        /proc/gpufreqv2/fix_target_opp_index; do
        et_gpu_save "$_n"
    done
    for _d in $(et_p /sys/class/devfreq); do
        [ -d "$_d" ] || continue
        case "$_d" in *gpu*|*kgsl*|*mali*) ;; *) continue ;; esac
        _r=${_d#"$ET_ROOT"}
        et_gpu_save "${_r}/governor"
        et_gpu_save "${_r}/min_freq"
        et_gpu_save "${_r}/max_freq"
    done
}

et_gpu_adreno() {
    _cap=$1
    _state=$2
    _base=/sys/class/kgsl/kgsl-3d0
    [ -d "$(et_p "$_base")" ] || return 0

    _num=$(et_read "${_base}/num_pwrlevels" '0')
    if et_is_number "${_num:-}" && [ "$_num" -gt 1 ]; then
        _last=$((_num - 1))
        if [ "$_cap" -ge 100 ]; then
            _minlvl=0; _maxlvl=0
        elif [ "$_state" = "idle" ] || [ "$_cap" -le 20 ]; then
            _minlvl=$_last; _maxlvl=$_last
        else
            _minlvl=$(awk -v n="$_num" -v p="$_cap" 'BEGIN { i = int((n-1) * (100-p) / 100 + 0.5); if (i<0) i=0; if (i>n-1) i=n-1; print i }')
            _maxlvl=$_last
        fi
        et_safe_write "$_minlvl" "${_base}/min_pwrlevel" "adreno min_pwrlevel"
        et_safe_write "$_maxlvl" "${_base}/max_pwrlevel" "adreno max_pwrlevel"
    fi

    _dev="${_base}/devfreq"
    if [ -d "$(et_p "$_dev")" ]; then
        _freq=$(et_pct_to_freq "$_dev" "$_cap")
        _fmin=$(et_gpu_lowest_freq "$_dev")
        _fmax=$(et_gpu_highest_freq "$_dev")
        et_is_number "$_freq" && [ "$_freq" -gt 0 ] || _freq=$_fmax
        if [ "$_cap" -ge 100 ]; then
            et_safe_write "$_freq" "${_dev}/max_freq" "adreno max_freq"
            et_safe_write "$_freq" "${_dev}/min_freq" "adreno min_freq"
            et_safe_write performance "${_dev}/governor" "adreno governor"
        elif [ "$_state" = "idle" ] || [ "$_cap" -le 20 ]; then
            et_safe_write "$_fmin" "${_dev}/max_freq" "adreno max_freq"
            et_safe_write "$_fmin" "${_dev}/min_freq" "adreno min_freq"
            et_safe_write powersave "${_dev}/governor" "adreno governor"
        else
            et_safe_write "$_freq" "${_dev}/max_freq" "adreno max_freq"
            et_safe_write "$_fmin" "${_dev}/min_freq" "adreno min_freq"
            et_safe_write msm-adreno-tz "${_dev}/governor" "adreno governor"
        fi
    fi

    if [ "$_cap" -ge 100 ]; then
        et_safe_write 1 "${_base}/force_clk_on" "adreno force_clk_on"
        et_safe_write 0 "${_base}/bus_split" "adreno bus_split"
        et_safe_write 1000 "${_base}/idle_timer" "adreno idle_timer"
    else
        et_safe_write 0 "${_base}/force_clk_on" "adreno force_clk_on"
        et_safe_write 1 "${_base}/bus_split" "adreno bus_split"
        et_safe_write 80 "${_base}/idle_timer" "adreno idle_timer"
    fi
}

et_gpu_mali() {
    _cap=$1
    _state=$2
    _base=""
    [ -d "$(et_p /sys/class/misc/mali0/device)" ] && _base=/sys/class/misc/mali0/device
    if [ -z "$_base" ]; then
        for _p in $(et_p /sys/devices/platform); do
            case "$_p" in *.mali) _base=${_p#"$ET_ROOT"}; break ;; esac
        done
    fi
    [ -n "$_base" ] || return 0

    if [ -d "$(et_p "${_base}/devfreq")" ]; then
        _dev="${_base}/devfreq"
    else
        _dev="$_base"
    fi
    _freq=$(et_pct_to_freq "$_dev" "$_cap")
    _fmin=$(et_gpu_lowest_freq "$_dev")
    _fmax=$(et_gpu_highest_freq "$_dev")
    et_is_number "$_freq" && [ "$_freq" -gt 0 ] || _freq=$_fmax
    if [ "$_cap" -ge 100 ]; then
        et_safe_write "$_freq" "${_dev}/max_freq" "mali max_freq"
        et_safe_write "$_freq" "${_dev}/min_freq" "mali min_freq"
        et_safe_write performance "${_dev}/governor" "mali governor"
        et_safe_write always_on "${_base}/power_policy" "mali power_policy"
    elif [ "$_state" = "idle" ] || [ "$_cap" -le 20 ]; then
        et_safe_write "$_fmin" "${_dev}/max_freq" "mali max_freq"
        et_safe_write "$_fmin" "${_dev}/min_freq" "mali min_freq"
        et_safe_write powersave "${_dev}/governor" "mali governor"
        et_safe_write coarse_demand "${_base}/power_policy" "mali power_policy"
    else
        et_safe_write "$_freq" "${_dev}/max_freq" "mali max_freq"
        et_safe_write "$_fmin" "${_dev}/min_freq" "mali min_freq"
        et_safe_write simple_ondemand "${_dev}/governor" "mali governor"
        et_safe_write coarse_demand "${_base}/power_policy" "mali power_policy"
    fi
}

et_gpu_mtk() {
    _cap=$1
    _state=$2
    if [ -d "$(et_p /proc/gpufreqv2)" ]; then
        if [ "$_cap" -ge 100 ]; then
            et_safe_write 0 /proc/gpufreqv2/fix_target_opp_index "mtk gpu opp 0"
        elif [ "$_state" = "idle" ] || [ "$_cap" -le 20 ]; then
            _idx=$(awk -F'[][]' '/\[/ {print $2}' "$(et_p /proc/gpufreqv2/gpufreq_opp_dump)" 2>/dev/null | tail -n 1)
            [ -n "$_idx" ] && et_safe_write "$_idx" /proc/gpufreqv2/fix_target_opp_index "mtk gpu opp idle"
        else
            _idx=$(awk -v p="$_cap" -F'[][ ]+' '
                /freq =/ {
                    f = $0; sub(/.*freq = /, "", f); sub(/[^0-9].*/, "", f)
                    if (f != "") { n++; freq[n] = f; idx[n] = $2 }
                }
                END {
                    if (n == 0) exit
                    best = 1
                    for (i = 1; i <= n; i++) if (freq[i] + 0 > freq[best] + 0) best = i
                    target = freq[best] * p / 100
                    pick = best
                    for (i = 1; i <= n; i++) {
                        if (freq[i] + 0 <= target && freq[i] + 0 > freq[pick] + 0) pick = i
                    }
                    print idx[pick]
                }' "$(et_p /proc/gpufreqv2/gpufreq_opp_dump)" 2>/dev/null)
            [ -n "$_idx" ] && et_safe_write "$_idx" /proc/gpufreqv2/fix_target_opp_index "mtk gpu opp"
        fi
    fi
    if [ -f "$(et_p /proc/gpufreq/gpufreq_opp_freq)" ]; then
        if [ "$_cap" -ge 100 ]; then
            et_safe_write 0 /proc/gpufreq/gpufreq_opp_freq "mtk gpu freq max"
        elif [ "$_state" = "idle" ] || [ "$_cap" -le 20 ]; then
            _f=$(awk -F'freq = ' '/freq =/ {print $2; exit}' "$(et_p /proc/gpufreq/gpufreq_opp_dump)" 2>/dev/null | tr -dc '0-9')
            [ -n "$_f" ] && et_safe_write "$_f" /proc/gpufreq/gpufreq_opp_freq "mtk gpu freq idle"
        fi
    fi
}

et_gpu_generic() {
    _cap=$1
    _state=$2
    for _d in $(et_p /sys/class/devfreq); do
        [ -d "$_d" ] || continue
        case "$_d" in *gpu*|*kgsl*|*mali*) ;; *) continue ;; esac
        _r=${_d#"$ET_ROOT"}
        _freq=$(et_pct_to_freq "$_r" "$_cap")
        _fmin=$(et_gpu_lowest_freq "$_r")
        _fmax=$(et_gpu_highest_freq "$_r")
        et_is_number "$_freq" && [ "$_freq" -gt 0 ] || _freq=$_fmax
        if [ "$_cap" -ge 100 ]; then
            et_safe_write "$_freq" "${_r}/max_freq" "devfreq max"
            et_safe_write "$_freq" "${_r}/min_freq" "devfreq min"
        elif [ "$_state" = "idle" ] || [ "$_cap" -le 20 ]; then
            et_safe_write "$_fmin" "${_r}/max_freq" "devfreq max"
            et_safe_write "$_fmin" "${_r}/min_freq" "devfreq min"
        else
            et_safe_write "$_freq" "${_r}/max_freq" "devfreq max"
            et_safe_write "$_fmin" "${_r}/min_freq" "devfreq min"
        fi
    done
}

et_gpu_apply() {
    _profile=${1:-${PROFILE:-smart}}
    _state=${2:-normal}
    et_config_load
    et_gpu_save_all

    _cap=$(et_profile_caps "$_profile" "$_state")
    if [ "${GPU_MODE}" != "auto" ]; then
        case "${GPU_MODE}" in
            max|performance) _cap=100 ;;
            min|powersave) _cap=20 ;;
            *[0-9]*) et_is_number "${GPU_MODE}" && _cap=$GPU_MODE ;;
        esac
    fi
    et_log INFO "gpu: profile=${_profile} state=${_state} cap=${_cap}%"

    et_gpu_adreno "$_cap" "$_state"
    et_gpu_mali "$_cap" "$_state"
    et_gpu_mtk "$_cap" "$_state"
    et_gpu_generic "$_cap" "$_state"

    et_state_set "gpu.cap" "$_cap"
    et_state_set "gpu.profile" "$_profile"
    et_state_set "gpu.state" "$_state"
}

et_gpu_restore() {
    et_log INFO "gpu: restoring originals"
    for _f in "${ET_STATE}"/gpu.*.val; do
        [ -f "$_f" ] || continue
        _k=$(basename "$_f" .val)
        _k=${_k#gpu.}
        _node=$(et_state_get "gpu.${_k}.node" '')
        _val=$(et_state_get "gpu.${_k}.val" '')
        [ -n "$_node" ] && [ -n "$_val" ] && et_safe_write "$_val" "$_node" "restore gpu"
        rm -f "${ET_STATE}/gpu.${_k}.val" "${ET_STATE}/gpu.${_k}.node" 2>/dev/null || true
    done
    rm -f "${ET_STATE}/gpu.cap" "${ET_STATE}/gpu.profile" "${ET_STATE}/gpu.state" 2>/dev/null || true
}

et_gpu_status() {
    printf 'profile=%s state=%s cap=%s%%\n' \
        "$(et_state_get gpu.profile '?')" "$(et_state_get gpu.state '?')" "$(et_state_get gpu.cap '?')"
    for _n in /sys/class/kgsl/kgsl-3d0/devfreq/governor \
              /sys/class/kgsl/kgsl-3d0/devfreq/min_freq \
              /sys/class/kgsl/kgsl-3d0/devfreq/max_freq \
              /sys/class/kgsl/kgsl-3d0/min_pwrlevel \
              /sys/class/kgsl/kgsl-3d0/max_pwrlevel \
              /proc/gpufreqv2/fix_target_opp_index; do
        [ -e "$(et_p "$_n")" ] && printf '%s=%s\n' "$_n" "$(et_read "$_n" '?')"
    done
}

et_gpu_vulkan() {
    _mode=${1:-status}
    case "$_mode" in
        on)
            mkdir -p "$ET_DATA"
            : >"$ET_VULKAN_FLAG"
            if et_have resetprop; then
                resetprop -n debug.hwui.renderer skiavk 2>/dev/null || true
            else
                setprop debug.hwui.renderer skiavk 2>/dev/null || true
            fi
            et_log OK "Vulkan HWUI enabled. Reboot to apply. If the UI misbehaves, run: et vulkan off"
            ;;
        off)
            rm -f "$ET_VULKAN_FLAG" 2>/dev/null || true
            if et_have resetprop; then
                resetprop --delete debug.hwui.renderer 2>/dev/null || true
            else
                setprop debug.hwui.renderer "" 2>/dev/null || true
            fi
            et_log OK "Vulkan HWUI disabled. Reboot to apply."
            ;;
        status)
            [ -f "$ET_VULKAN_FLAG" ] && printf 'vulkan: on (reboot pending=%s)\n' "$(getprop debug.hwui.renderer 2>/dev/null)" || printf 'vulkan: off\n'
            ;;
        apply-boot)
            [ -f "$ET_VULKAN_FLAG" ] || return 0
            if et_have resetprop; then
                resetprop -n debug.hwui.renderer skiavk 2>/dev/null || true
            else
                setprop debug.hwui.renderer skiavk 2>/dev/null || true
            fi
            ;;
    esac
}

case "${1:-status}" in
    apply) et_gpu_apply "${2:-}" "${3:-normal}" ;;
    restore) et_gpu_restore ;;
    status) et_gpu_status ;;
    vulkan) et_gpu_vulkan "${2:-status}" ;;
    *) et_die "unknown gpu command: $1" ;;
esac
