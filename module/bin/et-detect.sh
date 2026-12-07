#!/system/bin/sh
# Device, ROM and capability detection.
# shellcheck shell=sh
set -u

_BIN=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
# shellcheck source=et-common.sh
. "${_BIN}/et-common.sh"

et_soc_family() {
    _soc=$(et_soc_name | tr 'A-Z' 'a-z')
    _plat=$(getprop ro.board.platform 2>/dev/null | tr 'A-Z' 'a-z')
    _hw=$(getprop ro.hardware 2>/dev/null | tr 'A-Z' 'a-z')
    case "$_soc $_plat $_hw" in
        *qcom*|*qualcomm*|*sm[0-9]*|*msm*|*sdm*|*kona*|*lahaina*|*taro*|*kalama*|*pineapple*|*sun[0-9]*|*crow*|*blair*|*parrot*) printf 'qcom' ;;
        *mt[0-9]*|*mediatek*|*helio*|*dimensity*) printf 'mtk' ;;
        *exynos*|*samsung*|*universal*) printf 'exynos' ;;
        *tensor*|*gs[0-9]*|*zuma*|*ripcurrent*) printf 'tensor' ;;
        *tegra*) printf 'tegra' ;;
        *unisoc*|*ums*|*sc[0-9]*) printf 'unisoc' ;;
        *) printf 'other' ;;
    esac
}

et_gpu_family() {
    if [ -d "$(et_p /sys/class/kgsl/kgsl-3d0)" ]; then printf 'adreno'; return; fi
    if [ -d "$(et_p /proc/gpufreq)" ] || [ -d "$(et_p /proc/gpufreqv2)" ]; then printf 'mtk'; return; fi
    if [ -d "$(et_p /sys/class/misc/mali0/device)" ] || ls -d "$(et_p /sys/devices/platform)"/*.mali >/dev/null 2>&1; then printf 'mali'; return; fi
    if [ -d "$(et_p /sys/kernel/gpu)" ]; then printf 'exynos'; return; fi
    if [ -d "$(et_p /sys/kernel/tegra_gpu)" ]; then printf 'tegra'; return; fi
    printf 'generic'
}

et_gpu_paths() {
    for _p in /sys/class/kgsl/kgsl-3d0 /sys/class/kgsl/kgsl-3d0/devfreq /sys/class/misc/mali0/device /sys/kernel/gpu /sys/kernel/tegra_gpu; do
        [ -d "$(et_p "$_p")" ] && printf '%s\n' "$_p"
    done
    for _p in $(et_p /sys/class/devfreq); do
        [ -d "$_p" ] || continue
        case "$_p" in
            *gpu*|*kgsl*|*mali*) printf '%s\n' "${_p#"$ET_ROOT"}" ;;
        esac
    done
    for _p in $(et_p /sys/devices/platform); do
        [ -d "$_p" ] || continue
        case "$_p" in
            *.mali|*gpu*) printf '%s\n' "${_p#"$ET_ROOT"}" ;;
        esac
    done
    [ -d "$(et_p /proc/gpufreq)" ] && printf '%s\n' /proc/gpufreq
    [ -d "$(et_p /proc/gpufreqv2)" ] && printf '%s\n' /proc/gpufreqv2
}

et_thermal_zones() {
    for _z in $(et_p /sys/class/thermal)/thermal_zone*; do
        [ -r "$_z/temp" ] || continue
        _type=$(cat "$_z/type" 2>/dev/null || printf 'unknown')
        _t=$(cat "$_z/temp" 2>/dev/null || printf '0')
        et_is_number "${_t:-}" || continue
        [ "$_t" -gt 1000 ] && _t=$((_t / 1000))
        printf '%s|%s|%s\n' "$(basename "$_z")" "$_type" "$_t"
    done
}

et_conflict_modules() {
    for _m in $(et_p /data/adb/modules)/*; do
        [ -f "$_m/module.prop" ] || continue
        _id=$(grep '^id=' "$_m/module.prop" 2>/dev/null | cut -d= -f2-)
        _nm=$(grep '^name=' "$_m/module.prop" 2>/dev/null | cut -d= -f2-)
        case "$_id $_nm" in
            *encore*|*Encore*|*fde*|*FDE*|*thermal*|*Thermal*|*perf*|*Perf*|*governor*|*Governor*|*tweak*|*Tweak*)
                [ "$_id" = "$ET_ID" ] && continue
                printf '%s|%s\n' "$_id" "$_nm" ;;
        esac
    done
}

et_cpu_summary() {
    _i=0
    for _d in $(et_cpu_dirs); do
        _i=$((_i + 1))
        _gov=$(et_read "${_d}/scaling_governor" '?')
        _min=$(et_read "${_d}/cpuinfo_min_freq" '0')
        _max=$(et_read "${_d}/cpuinfo_max_freq" '0')
        _cur=$(et_read "${_d}/scaling_cur_freq" '0')
        _cpus=$(et_read "${_d}/affected_cpus" '' | tr ' ' ',')
        printf 'cluster%s|%s|%s|%s|%s|%s\n' "$_i" "$_cpus" "$_gov" "$_min" "$_max" "$_cur"
    done
}

et_report_human() {
    et_config_load
    _soc=$(et_soc_name)
    _fam=$(et_soc_family)
    _gpu=$(et_gpu_family)
    _rom=$(et_rom_name)
    _root=$(et_root_name)
    _sdk=$(et_android_sdk)
    _temp=$(et_temp_max)
    _bat=$(et_battery_pct)
    _ram=$(et_total_ram_kb)
    _free=$(et_free_ram_kb)
    _n=$(et_nproc)

    printf '\n'
    printf '  %s %s — compatibility report\n' "$ET_NAME" "$ET_VERSION"
    printf '  ------------------------------------------------------------\n'
    printf '  Device      : %s\n' "$_soc"
    printf '  SoC family  : %s\n' "$_fam"
    printf '  GPU family  : %s\n' "$_gpu"
    printf '  ROM         : %s (SDK %s)\n' "$_rom" "$_sdk"
    printf '  Device ID   : %s\n' "$(et_device_profile)"
    printf '  Panel       : %s\n' "$(et_device_panel)"
    printf '  Root        : %s\n' "$_root"
    printf '  CPU cores   : %s\n' "$_n"
    printf '  RAM         : %s total, %s available\n' "$(et_human_kb "$_ram")" "$(et_human_kb "$_free")"
    printf '  Battery     : %s%%%s\n' "$_bat" "$(et_charging && printf ' (charging)')"
    printf '  Max temp    : %s C\n' "$_temp"
    printf '  A/B slot    : %s\n' "$(getprop ro.boot.slot_suffix 2>/dev/null || printf 'A-only')"
    printf '  Dynamic     : %s\n' "$(getprop ro.boot.dynamic_partitions 2>/dev/null || printf '?')"
    printf '  SELinux     : %s\n' "$(getenforce 2>/dev/null || printf '?')"
    printf '  zram        : %s\n' "$([ -e "$(et_p /sys/block/zram0)" ] && printf present || printf none)"
    printf '  cgroup      : %s\n' "$([ -f "$(et_p /sys/fs/cgroup/cgroup.controllers)" ] && printf v2 || printf v1)"

    printf '\n  CPU clusters\n'
    _any=0
    for _line in $(et_cpu_summary); do
        _any=1
        _cl=${_line%%|*}; _rest=${_line#*|}
        _cpus=${_rest%%|*}; _rest=${_rest#*|}
        _gov=${_rest%%|*}; _rest=${_rest#*|}
        _min=${_rest%%|*}; _rest=${_rest#*|}
        _max=${_rest%%|*}; _cur=${_rest#*|}
        printf '    %-8s cpus=%-8s gov=%-12s %s..%s kHz (now %s)\n' "$_cl" "$_cpus" "$_gov" "$_min" "$_max" "$_cur"
    done
    [ "$_any" = 0 ] && printf '    no cpufreq nodes found (kernel may hide them)\n'

    printf '\n  GPU nodes\n'
    _any=0
    for _p in $(et_gpu_paths); do
        _any=1
        printf '    %s\n' "$_p"
    done
    [ "$_any" = 0 ] && printf '    no GPU control nodes found\n'

    printf '\n  Thermal zones\n'
    _count=0
    for _z in $(et_thermal_zones); do
        _count=$((_count + 1))
        [ "$_count" -le 12 ] && printf '    %s\n' "$(printf '%s' "$_z" | tr '|' ' ')"
    done
    [ "$_count" = 0 ] && printf '    none readable\n'
    [ "$_count" -gt 12 ] && printf '    ... and %s more\n' "$((_count - 12))"

    printf '\n  Conflicts\n'
    _any=0
    for _c in $(et_conflict_modules); do
        _any=1
        printf '    %s\n' "$(printf '%s' "$_c" | tr '|' ' ')"
    done
    [ "$_any" = 0 ] && printf '    none detected\n'
    [ "$_any" = 1 ] && printf '    warning: run one performance module at a time\n'

    printf '\n  Verdict\n'
    _verdict="READY"
    [ "$_sdk" -lt 26 ] 2>/dev/null && _verdict="UNSUPPORTED (Android 8+ required)"
    [ -z "$(et_cpu_dirs)" ] && _verdict="LIMITED (no cpufreq control; RAM/debloat still work)"
    [ "$_root" = "unknown" ] && _verdict="LIMITED (root manager not detected)"
    printf '    %s\n\n' "$_verdict"
}

et_report_json() {
    et_config_load
    _soc=$(et_soc_name)
    _gpu=$(et_gpu_family)
    _rom=$(et_rom_name)
    _root=$(et_root_name)
    _sdk=$(et_android_sdk)
    _temp=$(et_temp_max)
    _bat=$(et_battery_pct)
    _ram=$(et_total_ram_kb)
    _free=$(et_free_ram_kb)
    _prof=$(printf '%s' "${PROFILE:-smart}" | et_json_escape)
    _eff=$(et_state_get effective.state 'idle' | et_json_escape)
    _cap=$(et_state_get effective.cap '0')
    _dprof=$(et_device_profile | et_json_escape)
    _dpanel=$(et_device_panel | et_json_escape)
    _dref=$(et_device_refresh_max)

    printf '{"ok":true,"version":%s,"soc":%s,"soc_family":"%s","gpu":"%s","rom":%s,"device_profile":"%s","panel":"%s","refresh_max":%s,"root":"%s","sdk":%s,"temp":%s,"battery":%s,"ram_kb":%s,"free_kb":%s,"profile":"%s","effective":"%s","cap":%s,"slot":"%s","dynamic":"%s","selinux":"%s","clusters":[' \
        "$(et_json_str "$ET_VERSION")" "$(et_json_str "$_soc")" "$(et_soc_family)" "$_gpu" \
        "$(et_json_str "$_rom")" "$_dprof" "$_dpanel" "$_dref" "$_root" "$_sdk" "$_temp" "$_bat" "$_ram" "$_free" \
        "$_prof" "$_eff" "$_cap" \
        "$(getprop ro.boot.slot_suffix 2>/dev/null | et_json_escape || printf 'A-only')" \
        "$(getprop ro.boot.dynamic_partitions 2>/dev/null | et_json_escape || printf '?')" \
        "$(getenforce 2>/dev/null | et_json_escape || printf '?')"
    _first=1
    for _line in $(et_cpu_summary); do
        _cl=${_line%%|*}; _rest=${_line#*|}
        _cpus=${_rest%%|*}; _rest=${_rest#*|}
        _gov=${_rest%%|*}; _rest=${_rest#*|}
        _min=${_rest%%|*}; _rest=${_rest#*|}
        _max=${_rest%%|*}; _cur=${_rest#*|}
        [ "$_first" = 0 ] && printf ','
        _first=0
        printf '{"name":"%s","cpus":"%s","governor":"%s","min":%s,"max":%s,"cur":%s}' \
            "$_cl" "$_cpus" "$_gov" "$_min" "$_max" "$_cur"
    done
    printf '],"gpu_nodes":['
    _first=1
    for _p in $(et_gpu_paths); do
        [ "$_first" = 0 ] && printf ','
        _first=0
        printf '%s' "$(et_json_str "$_p")"
    done
    printf ']}\n'
}

et_device_info() {
    et_device_config
    printf 'id=%s\n' "${DEVICE_ID:-$(et_device_profile)}"
    printf 'name=%s\n' "${DEVICE_NAME:-$(et_device_name)}"
    printf 'models=%s\n' "${DEVICE_MODELS:-unknown}"
    printf 'soc=%s\n' "${DEVICE_SOC:-$(et_soc_name)}"
    printf 'gpu=%s\n' "${DEVICE_GPU:-$(et_gpu_family)}"
    printf 'panel=%s\n' "${DEVICE_PANEL:-$(et_device_panel)}"
    printf 'refresh_max=%s\n' "${DEVICE_REFRESH_MAX:-$(et_device_refresh_max)}"
    printf 'ram_gb=%s\n' "${DEVICE_RAM_GB:-?}"
    printf 'battery_mah=%s\n' "${DEVICE_BATTERY_MAH:-?}"
    printf 'android=%s\n' "${DEVICE_ANDROID:-$(et_rom_name)}"
    printf 'kernel_min=%s\n' "${DEVICE_KERNEL_MIN:-?}"
    printf 'notes=%s\n' "${DEVICE_NOTES:-}"
}

et_device_check() {
    et_device_config
    _fail=0
    _warn=0
    printf 'EnreZ device check: %s\n' "${DEVICE_NAME:-$(et_device_name)}"
    if [ "$(id -u 2>/dev/null)" = "0" ] || [ -n "$ET_ROOT" ]; then
        printf 'PASS root\n'
    else
        printf 'FAIL root (run as root)\n'
        _fail=$((_fail + 1))
    fi
    _prof=$(et_device_profile)
    if [ "$_prof" != "generic" ]; then
        printf 'PASS profile=%s\n' "$_prof"
    else
        printf 'WARN profile=generic (generic tuning will be used)\n'
        _warn=$((_warn + 1))
    fi
    _n=0
    for _p in $(et_cpu_dirs); do _n=$((_n + 1)); done
    if [ "$_n" -gt 0 ]; then printf 'PASS cpufreq policies=%s\n' "$_n"; else printf 'FAIL cpufreq nodes\n'; _fail=$((_fail + 1)); fi
    _g=0
    for _p in $(et_gpu_paths); do _g=$((_g + 1)); done
    if [ "$_g" -gt 0 ]; then printf 'PASS gpu nodes=%s\n' "$_g"; else printf 'WARN gpu nodes not found\n'; _warn=$((_warn + 1)); fi
    if et_have settings; then printf 'PASS settings\n'; else printf 'FAIL settings command\n'; _fail=$((_fail + 1)); fi
    if et_have pm; then printf 'PASS pm\n'; else printf 'FAIL pm command\n'; _fail=$((_fail + 1)); fi
    _bat=$(et_battery_pct 2>/dev/null || printf '%s' '-1')
    if [ "$_bat" -ge 0 ] 2>/dev/null; then printf 'PASS battery=%s%%\n' "$_bat"; else printf 'WARN battery node\n'; _warn=$((_warn + 1)); fi
    _temp=$(et_temp_max 2>/dev/null || printf '0')
    if [ "$_temp" -ge 0 ] 2>/dev/null; then printf 'PASS temp=%sC\n' "$_temp"; else printf 'WARN thermal node\n'; _warn=$((_warn + 1)); fi
    if et_have appops; then
        _ov=$(appops get com.enrez.island SYSTEM_ALERT_WINDOW 2>/dev/null | head -n 1)
        case "$_ov" in *allow*) printf 'PASS island overlay\n' ;; *) printf 'WARN island overlay not granted\n'; _warn=$((_warn + 1)) ;; esac
    fi
    _nl=$(settings get secure enabled_notification_listeners 2>/dev/null)
    case "$_nl" in *com.enrez.island*) printf 'PASS island listener\n' ;; *) printf 'WARN island listener not enabled\n'; _warn=$((_warn + 1)) ;; esac
    printf 'summary: %s failure(s), %s warning(s)\n' "$_fail" "$_warn"
    [ "$_fail" -eq 0 ] || return 1
}

case "${1:-report}" in
    report|human) et_report_human ;;
    json) et_report_json ;;
    family) et_soc_family ;;
    gpu) et_gpu_family ;;
    gpu-paths) et_gpu_paths ;;
    thermal) et_thermal_zones ;;
    conflicts) et_conflict_modules ;;
    clusters) et_cpu_summary ;;
    device) et_device_info ;;
    device-check|check) et_device_check ;;
    *) et_die "unknown detect command: $1" ;;
esac
