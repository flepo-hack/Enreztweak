#!/system/bin/sh
# Display tuning: dark/night/reduced-white "OLED-like" mode, refresh rate,
# animation scales and brightness. Every change is saved and reversible.
# shellcheck shell=sh
set -u

_BIN=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
# shellcheck source=et-common.sh
. "${_BIN}/et-common.sh"

_DS="${ET_STATE}/display"

et_display_save() {
    _key=$1
    _value=$2
    et_mkdirs
    [ -f "${_DS}.${_key}" ] || printf '%s\n' "$_value" >"${_DS}.${_key}" 2>/dev/null || true
}

et_display_saved() {
    _key=$1
    [ -r "${_DS}.${_key}" ] && head -n 1 "${_DS}.${_key}" 2>/dev/null || printf ''
}

et_display_clear_saved() {
    rm -f "${_DS}".* 2>/dev/null || true
}

et_display_get() {
    settings get "$1" "$2" 2>/dev/null || printf 'null'
}

et_display_put() {
    settings put "$1" "$2" "$3" 2>/dev/null || true
}

et_display_del() {
    settings delete "$1" "$2" 2>/dev/null || true
}

et_display_restore_saved() {
    for _pair in "secure:ui_night_mode" "secure:night_display_activated" \
        "secure:night_display_color_temperature" "secure:reduce_bright_colors_activated" \
        "global:animator_duration_scale" "global:transition_animation_scale" \
        "global:window_animation_scale" "system:peak_refresh_rate" "system:min_refresh_rate"; do
        _ns=${_pair%%:*}
        _key=${_pair#*:}
        [ -f "${_DS}.${_key}" ] && et_display_restore_value "$_ns" "$_key"
    done
}

et_display_restore_value() {
    _ns=$1
    _key=$2
    _saved=$(et_display_saved "$_key")
    case "$_saved" in
        ''|null) et_display_del "$_ns" "$_key" ;;
        *) et_display_put "$_ns" "$_key" "$_saved" ;;
    esac
}

et_display_night() {
    case "${1:-}" in
        on)
            et_have cmd && cmd uimode night yes 2>/dev/null || true
            et_display_put secure ui_night_mode 2
            et_display_put secure night_display_activated 1
            printf 'Night mode on.\n'
            ;;
        off)
            et_have cmd && cmd uimode night no 2>/dev/null || true
            et_display_put secure ui_night_mode 1
            et_display_put secure night_display_activated 0
            printf 'Night mode off.\n'
            ;;
        auto)
            et_have cmd && cmd uimode night auto 2>/dev/null || true
            et_display_put secure ui_night_mode 0
            printf 'Night mode automatic.\n'
            ;;
        *) et_die "usage: et display night on|off|auto" ;;
    esac
}

et_display_refresh() {
    _hz=${1:-}
    case "$_hz" in
        auto)
            et_display_save peak_refresh_rate "$(et_display_get system peak_refresh_rate)"
            et_display_save min_refresh_rate "$(et_display_get system min_refresh_rate)"
            et_display_del system peak_refresh_rate
            et_display_del system min_refresh_rate
            printf 'Refresh rate: automatic.\n'
            ;;
        60|90|120)
            et_display_save peak_refresh_rate "$(et_display_get system peak_refresh_rate)"
            et_display_save min_refresh_rate "$(et_display_get system min_refresh_rate)"
            et_display_put system peak_refresh_rate "$_hz"
            et_display_put system min_refresh_rate "$_hz"
            printf 'Refresh rate: %s Hz.\n' "$_hz"
            ;;
        *) et_die "usage: et display refresh auto|60|90|120" ;;
    esac
}

et_display_animations() {
    case "${1:-}" in
        on)
            et_display_save animator_duration_scale "$(et_display_get global animator_duration_scale)"
            et_display_save transition_animation_scale "$(et_display_get global transition_animation_scale)"
            et_display_save window_animation_scale "$(et_display_get global window_animation_scale)"
            et_display_put global animator_duration_scale 1
            et_display_put global transition_animation_scale 1
            et_display_put global window_animation_scale 1
            printf 'Animations: 1x.\n'
            ;;
        off)
            et_display_save animator_duration_scale "$(et_display_get global animator_duration_scale)"
            et_display_save transition_animation_scale "$(et_display_get global transition_animation_scale)"
            et_display_save window_animation_scale "$(et_display_get global window_animation_scale)"
            et_display_put global animator_duration_scale 0
            et_display_put global transition_animation_scale 0
            et_display_put global window_animation_scale 0
            printf 'Animations: off.\n'
            ;;
        fast)
            et_display_save animator_duration_scale "$(et_display_get global animator_duration_scale)"
            et_display_save transition_animation_scale "$(et_display_get global transition_animation_scale)"
            et_display_save window_animation_scale "$(et_display_get global window_animation_scale)"
            et_display_put global animator_duration_scale 0.5
            et_display_put global transition_animation_scale 0.5
            et_display_put global window_animation_scale 0.5
            printf 'Animations: 0.5x.\n'
            ;;
        *) et_die "usage: et display animations on|off|fast" ;;
    esac
}

et_display_brightness() {
    _pct=${1:-}
    et_is_number "$_pct" || { et_die "usage: et display brightness 0-100"; return 1; }
    [ "$_pct" -ge 0 ] 2>/dev/null && [ "$_pct" -le 100 ] 2>/dev/null || { et_die "brightness must be 0-100"; return 1; }
    _val=$((_pct * 255 / 100))
    et_display_put system screen_brightness "$_val"
    printf 'Brightness: %s%% (%s/255).\n' "$_pct" "$_val"
}

et_display_oled_on() {
    et_mkdirs
    et_display_save ui_night_mode "$(et_display_get secure ui_night_mode)"
    et_display_save night_display_activated "$(et_display_get secure night_display_activated)"
    et_display_save night_display_color_temperature "$(et_display_get secure night_display_color_temperature)"
    et_display_save reduce_bright_colors_activated "$(et_display_get secure reduce_bright_colors_activated)"
    et_display_save animator_duration_scale "$(et_display_get global animator_duration_scale)"
    et_display_save transition_animation_scale "$(et_display_get global transition_animation_scale)"
    et_display_save window_animation_scale "$(et_display_get global window_animation_scale)"
    et_display_save peak_refresh_rate "$(et_display_get system peak_refresh_rate)"
    et_display_save min_refresh_rate "$(et_display_get system min_refresh_rate)"

    et_have cmd && cmd uimode night yes 2>/dev/null || true
    et_display_put secure ui_night_mode 2
    et_display_put secure night_display_activated 1
    et_display_put secure night_display_color_temperature 3400
    et_display_put secure reduce_bright_colors_activated 1
    et_display_put global animator_duration_scale 0.5
    et_display_put global transition_animation_scale 0.5
    et_display_put global window_animation_scale 0.5
    et_display_put system peak_refresh_rate 120
    et_display_put system min_refresh_rate 60
    et_state_set display.mode oled
    et_log OK "display: OLED-like mode on"
    printf 'OLED-like mode on: dark UI, warm night light, reduced white point,\n'
    printf '0.5x animations, 120 Hz peak / 60 Hz minimum where supported.\n'
    _profile=$(et_device_profile 2>/dev/null || printf generic)
    if [ "$_profile" = "oneplus-nord-ce3-lite" ]; then
        printf 'OnePlus Nord CE 3 Lite: panel is IPS LCD; this is a dark/night mode,\n'
        printf 'not true OLED black. Use it for comfort and battery, not contrast.\n'
    fi
}

et_display_oled_off() {
    if [ "$(et_state_get display.mode off)" != "oled" ] && [ ! -f "${_DS}.ui_night_mode" ]; then
        printf 'OLED-like mode is not on; nothing to restore.\n'
        return 0
    fi
    et_display_restore_value secure ui_night_mode
    et_display_restore_value secure night_display_activated
    et_display_restore_value secure night_display_color_temperature
    et_display_restore_value secure reduce_bright_colors_activated
    et_display_restore_value global animator_duration_scale
    et_display_restore_value global transition_animation_scale
    et_display_restore_value global window_animation_scale
    et_display_restore_value system peak_refresh_rate
    et_display_restore_value system min_refresh_rate
    _night=$(et_display_saved ui_night_mode)
    case "$_night" in
        2) et_have cmd && cmd uimode night yes 2>/dev/null || true ;;
        0) et_have cmd && cmd uimode night auto 2>/dev/null || true ;;
        *) et_have cmd && cmd uimode night no 2>/dev/null || true ;;
    esac
    et_display_clear_saved
    rm -f "${ET_STATE}/display.mode" 2>/dev/null || true
    et_log OK "display: OLED-like mode off"
    printf 'OLED-like mode off; saved display values restored.\n'
}

et_display_status() {
    printf 'device=%s\n' "$(et_device_profile 2>/dev/null || printf generic)"
    printf 'panel=%s\n' "$(et_device_panel 2>/dev/null || printf unknown)"
    printf 'oled=%s\n' "$(et_state_get display.mode off)"
    printf 'ui_night_mode=%s\n' "$(et_display_get secure ui_night_mode)"
    printf 'night_display=%s\n' "$(et_display_get secure night_display_activated)"
    printf 'reduce_bright=%s\n' "$(et_display_get secure reduce_bright_colors_activated)"
    printf 'animator_scale=%s\n' "$(et_display_get global animator_duration_scale)"
    printf 'peak_refresh=%s\n' "$(et_display_get system peak_refresh_rate)"
    printf 'min_refresh=%s\n' "$(et_display_get system min_refresh_rate)"
    printf 'brightness=%s\n' "$(et_display_get system screen_brightness)"
}

et_display_restore() {
    _saved=0
    for _k in ui_night_mode night_display_activated night_display_color_temperature reduce_bright_colors_activated animator_duration_scale transition_animation_scale window_animation_scale peak_refresh_rate min_refresh_rate; do
        [ -f "${_DS}.${_k}" ] && _saved=1
    done
    if [ "$(et_state_get display.mode off)" != "oled" ] && [ "$_saved" = 0 ]; then
        printf 'No display changes to restore.\n'
        return 0
    fi
    if [ "$(et_state_get display.mode off)" = "oled" ]; then
        et_display_oled_off
    else
        et_display_restore_saved
        et_display_clear_saved
        printf 'Display values restored.\n'
    fi
}

case "${1:-status}" in
    oled)
        case "${2:-}" in
            on) et_display_oled_on ;;
            off) et_display_oled_off ;;
            *) et_die "usage: et display oled on|off" ;;
        esac ;;
    night) et_display_night "${2:-}" ;;
    refresh) et_display_refresh "${2:-}" ;;
    animations) et_display_animations "${2:-}" ;;
    brightness) et_display_brightness "${2:-}" ;;
    status) et_display_status ;;
    restore) et_display_restore ;;
    *) et_die "usage: et display [oled on|off|night on|off|auto|refresh auto|60|90|120|animations on|off|fast|brightness 0-100|status|restore]" ;;
esac
