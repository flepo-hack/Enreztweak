#!/system/bin/sh
# Shared helpers for EnreZ Tweaks. Sourced, never executed.
# shellcheck shell=sh

# shellcheck disable=SC2034
ET_VERSION="1.3.7"
ET_ID="enreztweak"
# shellcheck disable=SC2034
ET_NAME="EnreZ Tweaks"

: "${ET_ROOT:=}"
: "${ET_QUIET:=0}"
: "${ET_DRY_RUN:=0}"

if [ -z "${MODDIR:-}" ]; then
    MODDIR=$(CDPATH='' cd -- "$(dirname -- "$0")/.." 2>/dev/null && pwd)
fi

ET_VERSION_CODE=$(sed -n 's/^versionCode=//p' "${MODDIR}/module.prop" 2>/dev/null | head -n 1)
case "${ET_VERSION_CODE:-}" in ''|*[!0-9]*) ET_VERSION_CODE=0 ;; esac

ET_DATA="${ET_ROOT}/data/adb/${ET_ID}"
ET_STATE="${ET_DATA}/state"
ET_CACHE="${ET_DATA}/cache"
ET_LOG_DIR="${ET_DATA}/logs"
ET_CONFIG="${ET_DATA}/config.conf"
ET_LOG="${ET_LOG_DIR}/${ET_ID}.log"
ET_STATUS="${ET_DATA}/status"
ET_UPDATE_URL=${ET_UPDATE_URL:-https://github.com/flepo-hack/Enreztweak/releases/latest/download/update.json}
ET_UPDATE_JSON="${ET_DATA}/update.json"
ET_UPDATE_LAST="${ET_DATA}/update.last"

# Android's system commands live in /system/bin. Some entry points (busybox
# httpd CGI) start with a minimal PATH, so normalize it.
if [ -d /system/bin ]; then
    case ":${PATH:-}:" in
        *:/system/bin:*) ;;
        *) if [ -n "${PATH:-}" ]; then PATH="/system/bin:/system/xbin:$PATH"; else PATH="/system/bin:/system/xbin"; fi; export PATH ;;
    esac
fi
for _p in "${MAGISKTMP:-}" /data/adb/ksu/bin /data/adb/ap/bin /data/adb/apd/bin; do
    [ -n "$_p" ] && [ -d "$_p" ] || continue
    case ":${PATH:-}:" in
        *":$_p:"*) ;;
        *) PATH="$_p:${PATH:-}"; export PATH ;;
    esac
done

# Expose busybox applets that toybox may lack (wget for Iris, sha256sum for the
# island download).
ET_BUSYBOX=""
for _bb in "${MAGISKTMP:-}/busybox" /data/adb/magisk/busybox /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox /data/adb/apd/bin/busybox; do
    [ -n "$_bb" ] && [ -x "$_bb" ] && { ET_BUSYBOX=$_bb; break; }
done
if [ -z "$ET_BUSYBOX" ]; then
    _bb=$(command -v busybox 2>/dev/null || true)
    [ -n "$_bb" ] && [ -x "$_bb" ] && ET_BUSYBOX=$_bb
fi
if [ -n "$ET_BUSYBOX" ] && [ -d "$ET_DATA" ]; then
    mkdir -p "${ET_DATA}/bin" 2>/dev/null || true
    for _a in wget sha256sum; do
        [ -e "${ET_DATA}/bin/${_a}" ] || ln -sf "$ET_BUSYBOX" "${ET_DATA}/bin/${_a}" 2>/dev/null || true
    done
    case ":${PATH:-}:" in
        *":${ET_DATA}/bin:"*) ;;
        *) PATH="${ET_DATA}/bin:${PATH:-}"; export PATH ;;
    esac
fi

# Resolve a path inside the (optionally faked) device root.
et_p() {
    printf '%s%s' "${ET_ROOT}" "$1"
}

et_mkdirs() {
    mkdir -p "$ET_DATA" "$ET_STATE" "$ET_CACHE" "$ET_LOG_DIR" 2>/dev/null || true
    chmod 700 "$ET_DATA" 2>/dev/null || true
}

et_now() {
    date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date
}

et_log() {
    _level=$1
    shift
    _msg=$*
    _line="$(et_now) [${_level}] ${_msg}"
    et_mkdirs
    printf '%s\n' "$_line" >>"$ET_LOG" 2>/dev/null || true
    if [ "${ET_QUIET}" != "1" ]; then
        case "$_level" in
            ERROR) printf '\033[31m%s\033[0m\n' "$_line" >&2 ;;
            WARN)  printf '\033[33m%s\033[0m\n' "$_line" >&2 ;;
            OK)    printf '\033[32m%s\033[0m\n' "$_line" >&2 ;;
            *)     printf '%s\n' "$_line" >&2 ;;
        esac
    fi
}

et_die() {
    et_log ERROR "$*"
    return 1
}

et_have() {
    command -v "$1" >/dev/null 2>&1
}

et_read() {
    _path=$(et_p "$1")
    if [ -r "$_path" ]; then
        _v=$(cat "$_path" 2>/dev/null | head -n 1)
        printf '%s' "${_v:-$2}"
    else
        printf '%s' "${2:-}"
    fi
}

et_read_all() {
    _path=$(et_p "$1")
    [ -r "$_path" ] && cat "$_path" 2>/dev/null || true
}

et_is_number() {
    case "${1:-}" in
        ''|*[!0-9-]*) return 1 ;;
        -) return 1 ;;
    esac
    return 0
}

et_clamp() {
    _v=$1 _lo=$2 _hi=$3
    [ "$_v" -lt "$_lo" ] && _v=$_lo
    [ "$_v" -gt "$_hi" ] && _v=$_hi
    printf '%s' "$_v"
}

# Write a value to a sysfs/procfs node. Never fatal. Returns 1 on failure.
et_safe_write() {
    _value=$1
    _path=$(et_p "$2")
    _label=${3:-$2}

    if [ "${ET_DRY_RUN}" = "1" ]; then
        et_log INFO "dry-run: ${_label} <- ${_value}"
        return 0
    fi
    if [ ! -e "$_path" ]; then
        et_log DEBUG "skip ${_label}: node missing"
        return 1
    fi
    if [ ! -w "$_path" ]; then
        chmod 644 "$_path" 2>/dev/null || true
    fi
    if [ ! -w "$_path" ]; then
        et_log WARN "skip ${_label}: not writable"
        return 1
    fi
    if printf '%s\n' "$_value" >"$_path" 2>/dev/null; then
        et_log DEBUG "${_label} <- ${_value}"
        return 0
    fi
    et_log WARN "write failed: ${_label} <- ${_value}"
    return 1
}

et_state_set() {
    et_mkdirs
    printf '%s\n' "$2" >"${ET_STATE}/$1" 2>/dev/null || true
}

et_state_get() {
    [ -r "${ET_STATE}/$1" ] && head -n 1 "${ET_STATE}/$1" 2>/dev/null || printf '%s' "${2:-}"
}

et_state_has() {
    [ -f "${ET_STATE}/$1" ]
}

et_write_public_status() {
    _profile=$(et_state_get effective.profile "${PROFILE:-smart}")
    _state=$(et_state_get effective.state "idle")
    _cap=$(et_state_get effective.cap "0")
    _temp=$(et_temp_max 2>/dev/null || printf '0')
    _bat=$(et_battery_pct 2>/dev/null || printf '%s' '-1')
    _charging=0
    et_charging && _charging=1
    _game=no
    _fg=$(et_foreground_package 2>/dev/null || true)
    [ -n "$_fg" ] && et_is_game "$_fg" && _game=yes
    _body="profile=${_profile}
state=${_state}
cap=${_cap}
temp=${_temp}
battery=${_bat}
charging=${_charging}
game=${_game}"
    for _path in "$(et_p /data/local/tmp/enreztweak_public)" "$(et_p /sdcard/Android/data/com.enrez.island/files/status)"; do
        _dir=$(dirname "$_path")
        mkdir -p "$_dir" 2>/dev/null || continue
        printf '%s\n' "$_body" >"${_path}.tmp" 2>/dev/null || continue
        chmod 0644 "${_path}.tmp" 2>/dev/null || true
        mv -f "${_path}.tmp" "$_path" 2>/dev/null || true
    done
}

et_cache_get() {
    [ -r "${ET_CACHE}/$1" ] && head -n 1 "${ET_CACHE}/$1" 2>/dev/null || printf '%s' "${2:-}"
}

et_cache_set() {
    et_mkdirs
    printf '%s\n' "$2" >"${ET_CACHE}/$1" 2>/dev/null || true
}

# Escape a value for a single-line JSON string.
et_json_escape() {
    sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/	/\\t/g' |
        awk 'BEGIN{ORS=""} {if (NR>1) printf "\\n"; printf "%s", $0}'
}

et_json_str() {
    printf '"%s"' "$(printf '%s' "${1:-}" | et_json_escape)"
}

et_urlencode() {
    _s=${1:-}
    if et_have jq; then
        printf '%s' "$_s" | jq -sRr @uri
        return
    fi
    printf '%s' "$_s" | awk 'BEGIN{for(i=1;i<256;i++)o[sprintf("%c",i)]=sprintf("%%%02X",i); o[" "]= "+"; for(i=48;i<58;i++)o[sprintf("%c",i)]=sprintf("%c",i); for(i=65;i<91;i++)o[sprintf("%c",i)]=sprintf("%c",i); for(i=97;i<123;i++)o[sprintf("%c",i)]=sprintf("%c",i); o["-"]="-";o["_"]="_";o["."]=".";o["~"]="~"} {for(i=1;i<=length($0);i++)printf "%s",o[substr($0,i,1)]}'
}

ET_UA="Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0 Mobile Safari/537.36"

# GET a URL to stdout. Returns non-zero on failure.
et_http_get() {
    _url=$1
    if et_have curl; then
        curl -fsSL --max-time "${ET_HTTP_TIMEOUT:-30}" -A "$ET_UA" "$_url" 2>/dev/null && return 0
    fi
    if et_have wget; then
        wget -q -O - -T "${ET_HTTP_TIMEOUT:-30}" -U "$ET_UA" "$_url" 2>/dev/null && return 0
        wget -q -O - "$_url" 2>/dev/null && return 0
    fi
    return 1
}

et_http_get_file() {
    _url=$1
    _out=$2
    if et_have curl; then
        curl -fsSL --max-time "${ET_HTTP_TIMEOUT:-120}" -A "$ET_UA" -o "$_out" "$_url" 2>/dev/null && return 0
    fi
    if et_have wget; then
        wget -q -O "$_out" -T "${ET_HTTP_TIMEOUT:-120}" -U "$ET_UA" "$_url" 2>/dev/null && return 0
    fi
    rm -f "$_out" 2>/dev/null
    return 1
}

# ---- module updates -------------------------------------------------------

et_update_field() {
    _key=$1
    [ -r "$ET_UPDATE_JSON" ] || return 1
    _flat=$(tr '\n\r\t' '   ' <"$ET_UPDATE_JSON" 2>/dev/null)
    case "$_key" in
        versionCode)
            printf '%s' "$_flat" | sed -n 's/.*"versionCode"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' | head -n 1 ;;
        version)
            printf '%s' "$_flat" | sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1 ;;
        zipUrl)
            printf '%s' "$_flat" | sed -n 's/.*"zipUrl"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1 ;;
        sha256)
            printf '%s' "$_flat" | sed -n 's/.*"sha256"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1 ;;
    esac
}

et_update_fetch() {
    _url=${1:-$ET_UPDATE_URL}
    mkdir -p "$ET_DATA" 2>/dev/null || true
    _body=$(et_http_get "$_url") || return 1
    [ -n "$_body" ] || return 1
    printf '%s\n' "$_body" >"$ET_UPDATE_JSON" 2>/dev/null || return 1
    _code=$(et_update_field versionCode)
    case "${_code:-}" in ''|*[!0-9]*) return 1 ;; esac
    return 0
}

et_update_check() {
    _quiet=${1:-}
    if ! et_update_fetch; then
        [ "$_quiet" = "--quiet" ] || printf 'Could not reach the update server.\n'
        return 2
    fi
    _ver=$(et_update_field version)
    _code=$(et_update_field versionCode)
    _zip=$(et_update_field zipUrl)
    _sha=$(et_update_field sha256)
    if [ "${_code:-0}" -gt "${ET_VERSION_CODE:-0}" ]; then
        et_state_set "update.available" "$_ver"
        et_state_set "update.versionCode" "$_code"
        et_state_set "update.zipUrl" "$_zip"
        et_state_set "update.sha256" "$_sha"
        [ "$_quiet" = "--quiet" ] || {
            printf 'Update available: %s (installed %s, code %s -> %s)\n' \
                "$_ver" "$ET_VERSION" "$ET_VERSION_CODE" "$_code"
            printf 'Download and install from the Action menu or WebUI.\n'
        }
        return 0
    fi
    rm -f "$ET_UPDATE_JSON" 2>/dev/null || true
    et_state_set "update.available" ""
    et_state_set "update.versionCode" ""
    [ "$_quiet" = "--quiet" ] || printf 'EnreZ Tweaks is up to date (%s, code %s).\n' "$ET_VERSION" "$ET_VERSION_CODE"
    return 1
}

et_update_download() {
    if [ ! -r "$ET_UPDATE_JSON" ] && ! et_update_fetch; then
        printf 'Could not fetch update metadata.\n'
        return 1
    fi
    _ver=$(et_update_field version)
    _zip=$(et_update_field zipUrl)
    _sha=$(et_update_field sha256)
    [ -n "$_ver" ] && [ -n "$_zip" ] || { printf 'Update metadata is incomplete.\n'; return 1; }
    _dir=$(et_p /sdcard/Download)
    mkdir -p "$_dir" 2>/dev/null || _dir="$ET_DATA"
    _out=${1:-"$_dir/EnreZ-Tweaks-${_ver}.zip"}
    et_http_get_file "$_zip" "$_out" || { printf 'Download failed: %s\n' "$_zip"; return 1; }
    if [ -n "$_sha" ] && et_have sha256sum; then
        _got=$(sha256sum "$_out" 2>/dev/null | awk '{print $1}')
        if [ "$_got" != "$_sha" ]; then
            rm -f "$_out" 2>/dev/null || true
            printf 'Checksum mismatch for %s.\n' "$_out"
            return 1
        fi
    fi
    printf '%s\n' "$_out"
}

et_update_install() {
    _zip=${1:-}
    if [ -z "$_zip" ]; then
        _zip=$(et_update_download) || return 1
    fi
    [ -f "$_zip" ] || { printf 'Update ZIP not found: %s\n' "$_zip"; return 1; }
    if et_have magisk; then
        magisk --install-module "$_zip" && { printf 'Update queued in Magisk. Reboot to apply.\n'; return 0; }
    fi
    if et_have ksud; then
        ksud module install "$_zip" && { printf 'Update queued in KernelSU. Reboot to apply.\n'; return 0; }
    fi
    if et_have apd; then
        apd module install "$_zip" && { printf 'Update queued in APatch. Reboot to apply.\n'; return 0; }
    fi
    printf 'Could not install automatically. Open Magisk/KernelSU/APatch and install:\n  %s\n' "$_zip"
    return 1
}

et_update_maybe() {
    et_config_load
    [ "${AUTO_UPDATE:-1}" = "1" ] || return 0
    _now=$(date +%s 2>/dev/null || printf '0')
    _last=$(cat "$ET_UPDATE_LAST" 2>/dev/null || printf '0')
    case "$_last" in ''|*[!0-9]*) _last=0 ;; esac
    [ "$_now" -gt 0 ] && [ $((_now - _last)) -lt "${AUTO_UPDATE_INTERVAL:-86400}" ] && return 0
    printf '%s\n' "$_now" >"$ET_UPDATE_LAST" 2>/dev/null || true
    if et_update_check --quiet; then
        et_log INFO "update available: $(et_update_field version)"
        if [ "${AUTO_UPDATE_INSTALL:-0}" = "1" ]; then
            et_update_install >/dev/null 2>&1 || true
        fi
    fi
}

et_update_status() {
    et_config_load
    printf 'installed=%s code=%s\n' "$ET_VERSION" "$ET_VERSION_CODE"
    printf 'available=%s\n' "$(et_state_get update.available 'none')"
    printf 'auto=%s install=%s interval=%ss\n' "${AUTO_UPDATE:-1}" "${AUTO_UPDATE_INSTALL:-0}" "${AUTO_UPDATE_INTERVAL:-86400}"
}

# POST a JSON body. $1=url $2=json $3...=extra curl args (e.g. -H)
et_http_post_json() {
    _url=$1
    _body=$2
    shift 2
    if et_have curl; then
        printf '%s' "$_body" | curl -fsSL --max-time "${ET_HTTP_TIMEOUT:-90}" \
            -A "$ET_UA" -H 'Content-Type: application/json' "$@" \
            --data-binary @- "$_url" 2>/dev/null && return 0
        return 1
    fi
    if et_have wget; then
        _tmp=$(mktemp 2>/dev/null || printf '/data/local/tmp/et-post-%s' "$$")
        printf '%s' "$_body" >"$_tmp" 2>/dev/null || true
        wget -q -O - -T "${ET_HTTP_TIMEOUT:-90}" \
            --header='Content-Type: application/json' "$@" \
            --post-file="$_tmp" "$_url" 2>/dev/null && { rm -f "$_tmp"; return 0; }
        rm -f "$_tmp" 2>/dev/null || true
    fi
    return 1
}

et_nproc() {
    _n=$(getconf _NPROCESSORS_ONLN 2>/dev/null || true)
    et_is_number "${_n:-}" && [ "$_n" -gt 0 ] && { printf '%s' "$_n"; return; }
    _n=$(grep -c '^processor' "$(et_p /proc/cpuinfo)" 2>/dev/null || true)
    et_is_number "${_n:-}" && [ "$_n" -gt 0 ] && { printf '%s' "$_n"; return; }
    printf '1'
}

et_total_ram_kb() {
    _kb=$(awk '/^MemTotal:/ {print $2}' "$(et_p /proc/meminfo)" 2>/dev/null | head -n 1)
    et_is_number "${_kb:-}" && printf '%s' "$_kb" || printf '0'
}

et_free_ram_kb() {
    _kb=$(awk '/^MemAvailable:/ {print $2}' "$(et_p /proc/meminfo)" 2>/dev/null | head -n 1)
    et_is_number "${_kb:-}" && printf '%s' "$_kb" || printf '0'
}

et_load_pct() {
    _load=$(cut -d' ' -f1 "$(et_p /proc/loadavg)" 2>/dev/null)
    _n=$(et_nproc)
    awk -v l="${_load:-0}" -v n="$_n" 'BEGIN { p = (l * 100.0) / (n > 0 ? n : 1); if (p > 100) p = 100; printf "%d", p }'
}

# Actual CPU busy percentage from two /proc/stat samples. Falls back to loadavg.
et_cpu_busy_pct() {
    _stat=$(et_p /proc/stat)
    [ -r "$_stat" ] || { et_load_pct; return; }
    _read_cpu() {
        awk '/^cpu / { idle=$5+$6; total=0; for (i=2; i<=8; i++) total+=$i; print total, idle }' "$_stat" 2>/dev/null
    }
    _a=$(_read_cpu)
    [ -n "$_a" ] || { et_load_pct; return; }
    _t1=${_a% *}; _i1=${_a#* }
    _sec=${DEMAND_SAMPLE_SEC:-1}
    case "$_sec" in ''|*[!0-9]*) _sec=1 ;; esac
    [ "$_sec" -gt 0 ] && sleep "$_sec"
    _b=$(_read_cpu)
    [ -n "$_b" ] || { et_load_pct; return; }
    _t2=${_b% *}; _i2=${_b#* }
    awk -v t1="$_t1" -v i1="$_i1" -v t2="$_t2" -v i2="$_i2" 'BEGIN {
        dt=t2-t1; di=i2-i1
        if (dt <= 0) { print 0; exit }
        p=100.0*(dt-di)/dt
        if (p < 0) p=0; if (p > 100) p=100
        printf "%d", p
    }'
}

et_screen_on() {
    for _b in /sys/class/leds/lcd-backlight/brightness /sys/class/backlight/*/brightness /sys/class/leds/panel-backlight/brightness; do
        _p=$(et_p "$_b")
        if [ -r "$_p" ]; then
            _v=$(cat "$_p" 2>/dev/null)
            et_is_number "${_v:-}" && { [ "$_v" -gt 0 ] && return 0 || return 1; }
        fi
    done
    if et_have dumpsys; then
        _w=$(dumpsys power 2>/dev/null | grep -m1 'mWakefulness=' | sed 's/.*mWakefulness=//' | cut -d' ' -f1)
        case "$_w" in
            Awake|Dreaming) return 0 ;;
            Asleep|Dozing) return 1 ;;
        esac
    fi
    return 0
}

et_battery_pct() {
    _v=$(et_read /sys/class/power_supply/battery/capacity '')
    if et_is_number "${_v:-}"; then printf '%s' "$_v"; return; fi
    _v=$(et_read /sys/class/power_supply/bms/capacity '')
    if et_is_number "${_v:-}"; then printf '%s' "$_v"; return; fi
    if et_have dumpsys; then
        _v=$(dumpsys battery 2>/dev/null | awk -F': ' '/level/ {print $2; exit}')
        et_is_number "${_v:-}" && { printf '%s' "$_v"; return; }
    fi
    printf '0'
}

et_charging() {
    _s=$(et_read /sys/class/power_supply/battery/status '')
    case "$_s" in Charging|Full) return 0 ;; esac
    _o=$(et_read /sys/class/power_supply/battery/online '0')
    [ "$_o" = "1" ] && return 0
    return 1
}

et_temp_max() {
    _max=-1000
    for _z in $(et_p /sys/class/thermal)/thermal_zone*; do
        [ -r "$_z/temp" ] || continue
        _t=$(cat "$_z/temp" 2>/dev/null)
        et_is_number "${_t:-}" || continue
        [ "$_t" -gt 1000 ] && _t=$((_t / 1000))
        [ "$_t" -lt -40 ] || [ "$_t" -gt 150 ] && continue
        [ "$_t" -gt "$_max" ] && _max=$_t
    done
    [ "$_max" -gt -1000 ] && printf '%s' "$_max" || printf '0'
}

et_soc_name() {
    for _f in /proc/device-tree/model /sys/devices/soc0/machine; do
        _p=$(et_p "$_f")
        if [ -r "$_p" ]; then
            _v=$(tr -d '\000' <"$_p" 2>/dev/null | head -n 1)
            [ -n "$_v" ] && { printf '%s' "$_v"; return; }
        fi
    done
    _v=$(getprop ro.soc.model 2>/dev/null)
    [ -n "$_v" ] && { printf '%s' "$_v"; return; }
    _v=$(getprop ro.board.platform 2>/dev/null)
    [ -n "$_v" ] && { printf '%s' "$_v"; return; }
    _v=$(getprop ro.hardware 2>/dev/null)
    printf '%s' "${_v:-unknown}"
}

et_rom_name() {
    for _prop in ro.build.version.oplusrom ro.build.version.oxygenos ro.mi.os.version.name ro.build.display.id ro.build.version.release; do
        _v=$(getprop "$_prop" 2>/dev/null)
        [ -n "$_v" ] && { printf '%s' "$_v"; return; }
    done
    printf 'Android'
}

et_device_profile() {
    _model=$(getprop ro.product.model 2>/dev/null)
    _soc=$(et_soc_name 2>/dev/null)
    case "$_model $_soc" in
        *CPH2467*|*CPH2465*|*"Nord CE 3 Lite"*|*SM6375*|*sm6375*)
            printf 'oneplus-nord-ce3-lite' ;;
        *) printf 'generic' ;;
    esac
}

et_device_name() {
    case "$(et_device_profile)" in
        oneplus-nord-ce3-lite) printf 'OnePlus Nord CE 3 Lite 5G' ;;
        *) getprop ro.product.model 2>/dev/null || printf 'Android device' ;;
    esac
}

et_device_panel() {
    case "$(et_device_profile)" in
        oneplus-nord-ce3-lite) printf 'IPS LCD 120Hz' ;;
        *) printf 'unknown' ;;
    esac
}

et_device_refresh_max() {
    case "$(et_device_profile)" in
        oneplus-nord-ce3-lite) printf '120' ;;
        *) printf '0' ;;
    esac
}

et_device_config() {
    _cfg="${MODDIR}/config/devices/$(et_device_profile).conf"
    # shellcheck disable=SC1090
    [ -r "$_cfg" ] && . "$_cfg" 2>/dev/null || true
}

et_android_sdk() {
    _v=$(getprop ro.build.version.sdk 2>/dev/null)
    et_is_number "${_v:-}" && printf '%s' "$_v" || printf '0'
}

et_root_name() {
    if [ -n "${KSU:-}" ] || [ -d "$(et_p /data/adb/ksu)" ]; then printf 'KernelSU'; return; fi
    if [ -n "${APATCH:-}" ] || [ -d "$(et_p /data/adb/ap)" ]; then printf 'APatch'; return; fi
    if [ -n "${MAGISK_VER:-}" ] || [ -d "$(et_p /data/adb/magisk)" ]; then printf 'Magisk'; return; fi
    printf 'unknown'
}

et_foreground_package() {
    _cached=$(et_cache_get "fg.ts" '')
    _now=$(date +%s 2>/dev/null || printf '0')
    if [ -n "$_cached" ] && [ "$_now" -gt 0 ]; then
        _ts=$(et_cache_get "fg.at" '0')
        [ $((_now - _ts)) -le 5 ] && { printf '%s' "$_cached"; return; }
    fi

    _pkg=""
    if et_have dumpsys; then
        _pkg=$(dumpsys activity activities 2>/dev/null |
            grep -m1 -E 'topResumedActivity|mResumedActivity|ResumedActivity' |
            sed -n 's/.*[[:space:]]\([A-Za-z0-9_.]*\)\/[A-Za-z0-9_.$]*.*/\1/p')
        [ -z "$_pkg" ] && _pkg=$(dumpsys window 2>/dev/null |
            grep -m1 -E 'mCurrentFocus|mFocusedApp' |
            sed -n 's/.*[[:space:]]\([A-Za-z0-9_.]*\)\/[A-Za-z0-9_.$]*.*/\1/p')
    fi

    if [ -z "$_pkg" ]; then
        for _f in /dev/cpuset/top-app/tasks /sys/fs/cgroup/devices/top-app/tasks /sys/fs/cgroup/cpuset/top-app/tasks; do
            _p=$(et_p "$_f")
            [ -r "$_p" ] || continue
            for _pid in $(head -n 5 "$_p" 2>/dev/null); do
                _cl=$(tr '\000' '\n' <"$(et_p "/proc/${_pid}/cmdline")" 2>/dev/null | head -n 1)
                case "$_cl" in
                    *:*) _cl=${_cl%%:*} ;;
                esac
                case "$_cl" in
                    ''|*/*|*' '*) continue ;;
                esac
                _pkg=$_cl
                break
            done
            [ -n "$_pkg" ] && break
        done
    fi

    et_cache_set "fg.ts" "$_pkg"
    et_cache_set "fg.at" "$_now"
    printf '%s' "$_pkg"
}

# Strong, cheap game signal: engine libraries shipped with the APK.
et_pkg_has_game_engine() {
    _pkg=$1
    et_have pm || return 1
    _apk=$(pm path "$_pkg" 2>/dev/null | head -n 1 | sed 's/^package://')
    [ -n "$_apk" ] || return 1
    _dir=$(dirname "$_apk")
    for _lib in libunity.so libil2cpp.so libUE4.so libUnreal.so libcocos2d.so libcocos2dcpp.so libgodot_android.so libmain.so; do
        [ -e "${_dir}/lib/arm64/${_lib}" ] && return 0
        [ -e "${_dir}/lib/arm/${_lib}" ] && return 0
    done
    return 1
}

et_is_game() {
    _pkg=${1:-}
    [ -n "$_pkg" ] || return 1
    _cached=$(et_cache_get "game.${_pkg}" '')
    [ -n "$_cached" ] && return "$_cached"

    _res=1
    for _list in "${MODDIR}/config/games.txt" "${ET_DATA}/games.txt"; do
        [ -r "$_list" ] || continue
        while IFS= read -r _line; do
            case "$_line" in ''|\#*) continue ;; esac
            _pat=${_line%%|*}
            # shellcheck disable=SC2254
            case "$_pat" in
                *'*') case "$_pkg" in ${_pat}) _res=0 ;; esac ;;
                *) [ "$_pkg" = "$_pat" ] && _res=0 ;;
            esac
            [ "$_res" = 0 ] && break
        done <"$_list"
        [ "$_res" = 0 ] && break
    done

    if [ "$_res" != 0 ]; then
        case "$_pkg" in
            *game*|*Game*|*pubg*|*PUBG*|*genshin*|*Genshin*|*cod*|*CODM*|*freefire*|*FreeFire*|*minecraft*|*Minecraft*|*roblox*|*Roblox*|*clash*|*Clash*|*brawl*|*Brawl*|*fortnite*|*Fortnite*|*apex*|*Apex*|*mobilelegends*|*MobileLegends*|*honorofkings*|*wildrift*|*WildRift*|*pokemon*|*Pokemon*|*stumble*|*subway*|*Subway*|*temple*|*Temple*|*candy*|*Candy*|*angry*|*Angry*|*hillclimb*|*HillClimb*|*asphalt*|*Asphalt*|*nfs*|*NFS*|*fifa*|*FIFA*|*efootball*|*dreamleague*|*8ball*|*ludo*|*solitaire*|*uno*|*amongus*|*AmongUs*)
                _res=0 ;;
        esac
    fi

    if [ "$_res" != 0 ]; then
        et_pkg_has_game_engine "$_pkg" && _res=0
    fi

    et_cache_set "game.${_pkg}" "$_res"
    return "$_res"
}

et_ensure_config() {
    et_mkdirs
    if [ ! -f "$ET_CONFIG" ]; then
        cat >"$ET_CONFIG" <<'EOF'
# EnreZ Tweaks configuration. Edit with the Action menu or WebUI.
ENABLED=1
PROFILE=smart
AUTO_SWITCH=1
SMART_IDLE_CAP=40
SMART_LOAD_CAP=85
SMART_GAME_CAP=100
BALANCED_IDLE_CAP=35
BALANCED_LOAD_CAP=70
BALANCED_GAME_CAP=90
BATTERY_CAP=50
GAMING_IDLE_CAP=50
GAMING_LOAD_CAP=80
GAMING_GAME_CAP=100
CUSTOM_IDLE_CAP=40
CUSTOM_LOAD_CAP=70
CUSTOM_GAME_CAP=100
THERMAL_GUARD=1
THERMAL_LIMIT_C=78
THERMAL_EMERGENCY_C=85
THERMAL_UNLOCK=0
GPU_MODE=auto
FORCE_VULKAN=0
RAM_PROFILE=auto
BATTERY_PROFILE=auto
IDLE_THRESHOLD=8
GAME_DETECT=0
DEMAND_DETECT=1
DEMAND_LOAD_PCT=75
DEMAND_EXIT_PCT=45
DEMAND_HITS=3
DEMAND_HOLD_SEC=20
DEMAND_SAMPLE_SEC=1
AUTO_UPDATE=1
AUTO_UPDATE_INSTALL=0
AUTO_UPDATE_INTERVAL=86400
EOF
        chmod 600 "$ET_CONFIG" 2>/dev/null || true
    fi
}

# shellcheck disable=SC1090
et_config_load() {
    et_ensure_config
    . "$ET_CONFIG"
    ENABLED=${ENABLED:-1}
    PROFILE=${PROFILE:-smart}
    AUTO_SWITCH=${AUTO_SWITCH:-1}
    SMART_IDLE_CAP=${SMART_IDLE_CAP:-40}
    SMART_LOAD_CAP=${SMART_LOAD_CAP:-85}
    SMART_GAME_CAP=${SMART_GAME_CAP:-100}
    BALANCED_IDLE_CAP=${BALANCED_IDLE_CAP:-35}
    BALANCED_LOAD_CAP=${BALANCED_LOAD_CAP:-70}
    BALANCED_GAME_CAP=${BALANCED_GAME_CAP:-90}
    BATTERY_CAP=${BATTERY_CAP:-50}
    GAMING_IDLE_CAP=${GAMING_IDLE_CAP:-50}
    GAMING_LOAD_CAP=${GAMING_LOAD_CAP:-80}
    GAMING_GAME_CAP=${GAMING_GAME_CAP:-100}
    CUSTOM_IDLE_CAP=${CUSTOM_IDLE_CAP:-40}
    CUSTOM_LOAD_CAP=${CUSTOM_LOAD_CAP:-70}
    CUSTOM_GAME_CAP=${CUSTOM_GAME_CAP:-100}
    THERMAL_GUARD=${THERMAL_GUARD:-1}
    THERMAL_LIMIT_C=${THERMAL_LIMIT_C:-78}
    THERMAL_EMERGENCY_C=${THERMAL_EMERGENCY_C:-85}
    THERMAL_UNLOCK=${THERMAL_UNLOCK:-0}
    GPU_MODE=${GPU_MODE:-auto}
    FORCE_VULKAN=${FORCE_VULKAN:-0}
    RAM_PROFILE=${RAM_PROFILE:-auto}
    BATTERY_PROFILE=${BATTERY_PROFILE:-auto}
    IDLE_THRESHOLD=${IDLE_THRESHOLD:-8}
    GAME_DETECT=${GAME_DETECT:-0}
    DEMAND_DETECT=${DEMAND_DETECT:-1}
    DEMAND_LOAD_PCT=${DEMAND_LOAD_PCT:-75}
    DEMAND_EXIT_PCT=${DEMAND_EXIT_PCT:-45}
    DEMAND_HITS=${DEMAND_HITS:-3}
    DEMAND_HOLD_SEC=${DEMAND_HOLD_SEC:-20}
    DEMAND_SAMPLE_SEC=${DEMAND_SAMPLE_SEC:-1}
    AUTO_UPDATE=${AUTO_UPDATE:-1}
    AUTO_UPDATE_INSTALL=${AUTO_UPDATE_INSTALL:-0}
    AUTO_UPDATE_INTERVAL=${AUTO_UPDATE_INTERVAL:-86400}

    if [ ! -f "${ET_DATA}/.smart85" ]; then
        if [ "$SMART_LOAD_CAP" = "70" ]; then
            et_config_set SMART_LOAD_CAP 85
            SMART_LOAD_CAP=85
        fi
        : >"${ET_DATA}/.smart85" 2>/dev/null || true
    fi
}

et_config_set() {
    _key=$1
    _val=$2
    et_ensure_config
    if grep -q "^${_key}=" "$ET_CONFIG" 2>/dev/null; then
        sed -i "s|^${_key}=.*|${_key}=${_val}|" "$ET_CONFIG"
    else
        printf '%s=%s\n' "$_key" "$_val" >>"$ET_CONFIG"
    fi
}

# Map a percentage onto a cluster's real OPP list.
et_pct_to_freq() {
    _dir=$1
    _pct=$2
    _avail=$(et_read "${_dir}/scaling_available_frequencies" '')
    [ -n "$_avail" ] || _avail=$(et_read "${_dir}/available_frequencies" '')
    _avail=$(printf '%s\n' "$_avail" | tr ' ' '\n' | grep -E '^[0-9]+$' | sort -n | uniq)
    _min=$(et_read "${_dir}/cpuinfo_min_freq" '')
    _max=$(et_read "${_dir}/cpuinfo_max_freq" '')
    if ! et_is_number "${_min:-}" || [ "$_min" -le 0 ]; then
        _min=$(printf '%s\n' "$_avail" | head -n 1)
    fi
    if ! et_is_number "${_max:-}" || [ "$_max" -le 0 ]; then
        _max=$(printf '%s\n' "$_avail" | tail -n 1)
    fi
    et_is_number "${_min:-}" && et_is_number "${_max:-}" && [ "$_max" -gt 0 ] || { printf '0'; return; }
    printf '%s\n' "$_avail" | awk -v a="$_min" -v b="$_max" -v p="$_pct" '
        { f[NR] = $1 }
        END {
            if (NR == 0) { print 0; exit }
            if (p <= 0) { print f[1]; exit }
            if (p >= 100) { print f[NR]; exit }
            target = a + (b - a) * p / 100
            pick = f[1]
            for (i = 1; i <= NR; i++) if (f[i] <= target) pick = f[i]
            print pick
        }'
}

et_cpu_dirs() {
    _found=0
    for _p in $(et_p /sys/devices/system/cpu/cpufreq)/policy*; do
        [ -d "$_p" ] && { printf '%s\n' "${_p#"$ET_ROOT"}"; _found=1; }
    done
    [ "$_found" = 1 ] && return 0
    for _c in $(et_p /sys/devices/system/cpu)/cpu[0-9]*; do
        [ -d "$_c/cpufreq" ] && printf '%s\n' "${_c#"$ET_ROOT"}/cpufreq"
    done
}

et_best_governor() {
    _dir=$1
    _want=${2:-balanced}
    _avail=$(et_read "${_dir}/scaling_available_governors" '')
    [ -n "$_avail" ] || { printf ''; return; }
    if [ "$_want" = "performance" ]; then
        case " $_avail " in *" performance "*) printf 'performance'; return ;; esac
    fi
    if [ "$_want" = "powersave" ]; then
        for _g in powersave conservative; do
            case " $_avail " in *" $_g "*) printf '%s' "$_g"; return ;; esac
        done
    fi
    for _g in schedutil sched_pixel walt sugov_ext schedplus energy_step interactive ondemand conservative powersave performance; do
        case " $_avail " in *" $_g "*) printf '%s' "$_g"; return ;; esac
    done
    printf '%s' "${_avail%% *}"
}

et_profile_caps() {
    _profile=$1
    _state=$2
    case "$_profile" in
        performance) _cap=100 ;;
        smart)
            case "$_state" in idle) _cap=$SMART_IDLE_CAP ;; game|demand) _cap=100 ;; *) _cap=$SMART_LOAD_CAP ;; esac ;;
        balanced)
            case "$_state" in idle) _cap=$BALANCED_IDLE_CAP ;; game|demand) _cap=100 ;; *) _cap=$BALANCED_LOAD_CAP ;; esac ;;
        battery) _cap=$BATTERY_CAP ;;
        gaming)
            case "$_state" in idle) _cap=$GAMING_IDLE_CAP ;; game|demand) _cap=100 ;; *) _cap=$GAMING_LOAD_CAP ;; esac ;;
        custom)
            case "$_state" in idle) _cap=$CUSTOM_IDLE_CAP ;; game|demand) _cap=100 ;; *) _cap=$CUSTOM_LOAD_CAP ;; esac ;;
        *) _cap=$SMART_LOAD_CAP ;;
    esac
    printf '%s' "$_cap"
}

et_module_desc() {
    _profile=${1:-$PROFILE}
    _state=${2:-$EFFECTIVE_STATE}
    _cap=${3:-$EFFECTIVE_CAP}
    _temp=${4:-$(et_temp_max)}
    _bat=${5:-$(et_battery_pct)}
    _txt="${_profile}"
    [ -n "$_state" ] && _txt="${_txt}/${_state}"
    _txt="${_txt} ${_cap}% | ${_temp}C | ${_bat}%"
    printf '%s' "$_txt"
}

et_update_module_prop() {
    _desc=$1
    _prop="${MODDIR}/module.prop"
    [ -f "$_prop" ] || return 0
    if [ -f "${MODDIR}/module.prop.orig" ]; then
        cp -f "${MODDIR}/module.prop.orig" "$_prop" 2>/dev/null || true
    fi
    awk -v d="description=${_desc}" 'BEGIN{FS=OFS="="} $1=="description"{print d; next} {print}' \
        "$_prop" >"${_prop}.tmp" 2>/dev/null && mv -f "${_prop}.tmp" "$_prop" 2>/dev/null || true
    et_write_public_status
}

et_require_root() {
    if [ -z "$ET_ROOT" ] && [ "$(id -u 2>/dev/null)" != "0" ]; then
        et_log ERROR "This action needs root (run it from the Magisk Action button or su)."
        return 1
    fi
    return 0
}

et_restore_all() {
    et_log INFO "restoring stock values"
    # shellcheck source=/dev/null
    [ -r "${MODDIR}/bin/et-cpu.sh" ] && sh "${MODDIR}/bin/et-cpu.sh" restore
    [ -r "${MODDIR}/bin/et-gpu.sh" ] && sh "${MODDIR}/bin/et-gpu.sh" restore
    [ -r "${MODDIR}/bin/et-ram.sh" ] && sh "${MODDIR}/bin/et-ram.sh" restore
    [ -r "${MODDIR}/bin/et-battery.sh" ] && sh "${MODDIR}/bin/et-battery.sh" restore
    [ -r "${MODDIR}/bin/et-display.sh" ] && sh "${MODDIR}/bin/et-display.sh" restore
    rm -f "$ET_STATUS" "${ET_DATA}/demand.hits" 2>/dev/null || true
}

et_human_kb() {
    awk -v k="${1:-0}" 'BEGIN {
        if (k >= 1048576) printf "%.1f GB", k/1048576;
        else if (k >= 1024) printf "%.0f MB", k/1024;
        else printf "%d KB", k
    }'
}
