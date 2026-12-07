#!/system/bin/sh
# Kernel VM / RAM tuning and safe background cleanup.
# shellcheck shell=sh
set -u

_BIN=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
# shellcheck source=et-common.sh
. "${_BIN}/et-common.sh"

et_ram_save() {
    _k=$1
    _node=$2
    et_state_has "vm.${_k}.val" && return 0
    et_state_set "vm.${_k}.val" "$(et_read "$_node" '')"
    et_state_set "vm.${_k}.node" "$_node"
}

et_ram_save_all() {
    for _kv in \
        swappiness:/proc/sys/vm/swappiness \
        dirty_ratio:/proc/sys/vm/dirty_ratio \
        dirty_background_ratio:/proc/sys/vm/dirty_background_ratio \
        vfs_cache_pressure:/proc/sys/vm/vfs_cache_pressure \
        min_free_kbytes:/proc/sys/vm/min_free_kbytes \
        extra_free_kbytes:/proc/sys/vm/extra_free_kbytes \
        watermark_scale_factor:/proc/sys/vm/watermark_scale_factor \
        page_cluster:/proc/sys/vm/page-cluster; do
        et_ram_save "${_kv%%:*}" "${_kv#*:}"
    done
}

et_ram_values() {
    _profile=$1
    _state=$2
    _total=$(et_total_ram_kb)
    et_is_number "${_total:-}" && [ "$_total" -gt 0 ] || _total=4194304
    _minfree=$((_total / 100))
    [ "$_minfree" -lt 8192 ] && _minfree=8192
    [ "$_minfree" -gt 131072 ] && _minfree=131072
    _extra=$((_total / 50))
    [ "$_extra" -gt 262144 ] && _extra=262144

    case "$_profile" in
        performance)
            _swap=100; _dirty=15; _dirtybg=5; _vfs=50; _extra=$_extra; _wm=20; _pc=0 ;;
        battery)
            _swap=40; _dirty=20; _dirtybg=10; _vfs=200; _extra=0; _wm=10; _pc=3 ;;
        *)
            if [ "$_state" = "idle" ]; then
                _swap=30; _dirty=20; _dirtybg=10; _vfs=200; _extra=0; _wm=10; _pc=3
            elif [ "$_state" = "game" ] || [ "$_state" = "demand" ]; then
                _swap=100; _dirty=15; _dirtybg=5; _vfs=50; _extra=$_extra; _wm=20; _pc=0
            else
                _swap=60; _dirty=20; _dirtybg=10; _vfs=100; _extra=0; _wm=10; _pc=3
            fi ;;
    esac

    printf '%s %s %s %s %s %s %s %s\n' "$_swap" "$_dirty" "$_dirtybg" "$_vfs" "$_minfree" "$_extra" "$_wm" "$_pc"
}

et_ram_apply() {
    _profile=${1:-${PROFILE:-smart}}
    _state=${2:-normal}
    et_config_load
    et_ram_save_all

    if [ "${RAM_PROFILE}" != "auto" ]; then
        case "${RAM_PROFILE}" in
            performance|balanced|battery) _profile=$RAM_PROFILE ;;
        esac
    fi

    # shellcheck disable=SC2046
    set -- $(et_ram_values "$_profile" "$_state")
    _swap=$1; _dirty=$2; _dirtybg=$3; _vfs=$4; _minfree=$5; _extra=$6; _wm=$7; _pc=$8

    et_safe_write "$_swap" /proc/sys/vm/swappiness "vm.swappiness"
    et_safe_write "$_dirty" /proc/sys/vm/dirty_ratio "vm.dirty_ratio"
    et_safe_write "$_dirtybg" /proc/sys/vm/dirty_background_ratio "vm.dirty_background_ratio"
    et_safe_write "$_vfs" /proc/sys/vm/vfs_cache_pressure "vm.vfs_cache_pressure"
    et_safe_write "$_minfree" /proc/sys/vm/min_free_kbytes "vm.min_free_kbytes"
    et_safe_write "$_extra" /proc/sys/vm/extra_free_kbytes "vm.extra_free_kbytes"
    et_safe_write "$_wm" /proc/sys/vm/watermark_scale_factor "vm.watermark_scale_factor"
    et_safe_write "$_pc" /proc/sys/vm/page-cluster "vm.page-cluster"

    et_state_set "ram.profile" "$_profile"
    et_state_set "ram.state" "$_state"
}

et_ram_restore() {
    et_log INFO "ram: restoring originals"
    for _f in "${ET_STATE}"/vm.*.val; do
        [ -f "$_f" ] || continue
        _k=$(basename "$_f" .val)
        _k=${_k#vm.}
        _node=$(et_state_get "vm.${_k}.node" '')
        _val=$(et_state_get "vm.${_k}.val" '')
        [ -n "$_node" ] && [ -n "$_val" ] && et_safe_write "$_val" "$_node" "restore vm"
        rm -f "${ET_STATE}/vm.${_k}.val" "${ET_STATE}/vm.${_k}.node" 2>/dev/null || true
    done
    rm -f "${ET_STATE}/ram.profile" "${ET_STATE}/ram.state" 2>/dev/null || true
}

# Kill cached/background processes only. Android's am kill-all never touches the
# foreground app or a foreground service.
et_ram_free() {
    _before=$(et_free_ram_kb)
    et_log INFO "ram: am kill-all (background only)"
    if et_have am; then
        am kill-all 2>/dev/null || true
    fi
    if et_have sync; then
        sync 2>/dev/null || true
    fi
    # Drop page cache, dentries and inodes. Safe, but they are rebuilt on demand.
    if [ -w "$(et_p /proc/sys/vm/drop_caches)" ]; then
        et_safe_write 3 /proc/sys/vm/drop_caches "vm.drop_caches"
    fi
    sleep 1
    _after=$(et_free_ram_kb)
    _delta=$((_after - _before))
    [ "$_delta" -lt 0 ] && _delta=0
    printf 'Freed about %s (%s -> %s available)\n' "$(et_human_kb "$_delta")" "$(et_human_kb "$_before")" "$(et_human_kb "$_after")"
    et_log OK "ram: freed ${_delta} KB"
}

et_ram_zram() {
    _z=/sys/block/zram0
    [ -d "$(et_p "$_z")" ] || { printf 'zram: not present\n'; return 0; }
    _size=$(et_read "${_z}/disksize" '0')
    _algo=$(et_read "${_z}/comp_algorithm" '?')
    _stat=$(et_read "${_z}/mm_stat" '')
    et_is_number "${_size:-}" || _size=0
    printf 'zram0 size=%s algo=%s\n' "$(et_human_kb $((_size / 1024)))" "$_algo"
    [ -n "$_stat" ] && printf 'mm_stat: %s\n' "$_stat"
}

et_ram_trim() {
    et_log INFO "ram: fstrim"
    if et_have sm; then
        sm fstrim 2>/dev/null || true
    elif et_have fstrim; then
        for _m in /data /cache; do
            [ -d "$(et_p "$_m")" ] && fstrim "$(et_p "$_m")" 2>/dev/null || true
        done
    fi
    et_log OK "trim requested"
}

et_ram_status() {
    printf 'profile=%s state=%s\n' "$(et_state_get ram.profile '?')" "$(et_state_get ram.state '?')"
    printf 'MemTotal=%s MemAvailable=%s\n' "$(et_human_kb "$(et_total_ram_kb)")" "$(et_human_kb "$(et_free_ram_kb)")"
    for _k in swappiness dirty_ratio dirty_background_ratio vfs_cache_pressure min_free_kbytes extra_free_kbytes watermark_scale_factor; do
        printf '%s=%s\n' "$_k" "$(et_read "/proc/sys/vm/${_k}" '?')"
    done
}

case "${1:-status}" in
    apply) et_ram_apply "${2:-}" "${3:-normal}" ;;
    restore) et_ram_restore ;;
    free) et_ram_free ;;
    zram) et_ram_zram ;;
    trim) et_ram_trim ;;
    status) et_ram_status ;;
    *) et_die "unknown ram command: $1" ;;
esac
