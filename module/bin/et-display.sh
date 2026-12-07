#!/system/bin/sh
# Display tuning: OLED-like, auto and custom modes, colour, temperature,
# refresh rate, animation scales and brightness. Every change is reversible.
# shellcheck shell=sh
set -u

_BIN=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
# shellcheck source=et-common.sh
. "${_BIN}/et-common.sh"

_DS="${ET_STATE}/display"

et_display_save() {
    _s_key=$1
    _s_value=$2
    et_mkdirs
    [ -f "${_DS}.${_s_key}" ] || printf '%s\n' "$_s_value" >"${_DS}.${_s_key}" 2>/dev/null || true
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
        "secure:display_color_mode" "system:screen_color_mode" \
        "system:screen_brightness_mode" "system:screen_brightness" \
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

et_display_save_all() {
    et_mkdirs
    et_display_save ui_night_mode "$(et_display_get secure ui_night_mode)"
    et_display_save night_display_activated "$(et_display_get secure night_display_activated)"
    et_display_save night_display_color_temperature "$(et_display_get secure night_display_color_temperature)"
    et_display_save reduce_bright_colors_activated "$(et_display_get secure reduce_bright_colors_activated)"
    et_display_save display_color_mode "$(et_display_get secure display_color_mode)"
    et_display_save screen_color_mode "$(et_display_get system screen_color_mode)"
    et_display_save screen_brightness_mode "$(et_display_get system screen_brightness_mode)"
    et_display_save screen_brightness "$(et_display_get system screen_brightness)"
    et_display_save animator_duration_scale "$(et_display_get global animator_duration_scale)"
    et_display_save transition_animation_scale "$(et_display_get global transition_animation_scale)"
    et_display_save window_animation_scale "$(et_display_get global window_animation_scale)"
    et_display_save peak_refresh_rate "$(et_display_get system peak_refresh_rate)"
    et_display_save min_refresh_rate "$(et_display_get system min_refresh_rate)"
}

et_display_has_saved() {
    for _pair in "secure:ui_night_mode" "secure:night_display_activated" \
        "secure:night_display_color_temperature" "secure:reduce_bright_colors_activated" \
        "secure:display_color_mode" "system:screen_color_mode" \
        "system:screen_brightness_mode" "system:screen_brightness" \
        "global:animator_duration_scale" "global:transition_animation_scale" \
        "global:window_animation_scale" "system:peak_refresh_rate" "system:min_refresh_rate"; do
        _key=${_pair#*:}
        [ -f "${_DS}.${_key}" ] && return 0
    done
    return 1
}

et_display_night() {
    et_display_save ui_night_mode "$(et_display_get secure ui_night_mode)"
    et_display_save night_display_activated "$(et_display_get secure night_display_activated)"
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
            et_state_set display.mode custom
            printf 'Refresh rate: automatic.\n'
            ;;
        60|90|120)
            et_display_save peak_refresh_rate "$(et_display_get system peak_refresh_rate)"
            et_display_save min_refresh_rate "$(et_display_get system min_refresh_rate)"
            et_display_put system peak_refresh_rate "$_hz"
            et_display_put system min_refresh_rate "$_hz"
            et_state_set display.mode custom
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
    et_display_save screen_brightness "$(et_display_get system screen_brightness)"
    et_display_save screen_brightness_mode "$(et_display_get system screen_brightness_mode)"
    et_display_put system screen_brightness_mode 0
    et_display_put system screen_brightness "$_val"
    et_state_set display.mode custom
    printf 'Brightness: %s%% (%s/255).\n' "$_pct" "$_val"
}

et_display_color() {
    _mode=${1:-}
    et_display_save display_color_mode "$(et_display_get secure display_color_mode)"
    et_display_save screen_color_mode "$(et_display_get system screen_color_mode)"
    case "$_mode" in
        vivid) _v=1 ;;
        natural) _v=0 ;;
        srgb) _v=2 ;;
        auto)
            et_display_del secure display_color_mode
            et_display_del system screen_color_mode
            et_state_set display.mode custom
            printf 'Colour mode: automatic (vendor default).\n'
            return 0
            ;;
        *) et_die "usage: et display color vivid|natural|srgb|auto"; return 1 ;;
    esac
    et_display_put secure display_color_mode "$_v"
    et_display_put system screen_color_mode "$_v"
    et_state_set display.mode custom
    printf 'Colour mode: %s (vendor value %s; support depends on the ROM).\n' "$_mode" "$_v"
}

et_display_temp() {
    _k=${1:-}
    et_display_save night_display_color_temperature "$(et_display_get secure night_display_color_temperature)"
    et_display_save night_display_activated "$(et_display_get secure night_display_activated)"
    et_display_save ui_night_mode "$(et_display_get secure ui_night_mode)"
    case "$_k" in
        auto)
            et_display_del secure night_display_color_temperature
            et_display_put secure ui_night_mode 0
            et_have cmd && cmd uimode night auto 2>/dev/null || true
            et_state_set display.mode custom
            printf 'Night colour temperature: automatic.\n'
            ;;
        *)
            et_is_number "$_k" || { et_die "usage: et display temp 2200-6500|auto"; return 1; }
            [ "$_k" -ge 2200 ] 2>/dev/null && [ "$_k" -le 6500 ] 2>/dev/null || { et_die "temperature must be 2200-6500"; return 1; }
            et_display_put secure night_display_color_temperature "$_k"
            et_display_put secure night_display_activated 1
            et_display_put secure ui_night_mode 2
            et_have cmd && cmd uimode night yes 2>/dev/null || true
            et_state_set display.mode custom
            printf 'Night colour temperature: %s K (warm is lower, cool is higher).\n' "$_k"
            ;;
    esac
}

et_display_auto_on() {
    et_display_save_all
    et_have cmd && cmd uimode night auto 2>/dev/null || true
    et_display_put secure ui_night_mode 0
    et_display_put secure reduce_bright_colors_activated 0
    et_display_put global animator_duration_scale 1
    et_display_put global transition_animation_scale 1
    et_display_put global window_animation_scale 1
    et_display_put system peak_refresh_rate 120
    et_display_put system min_refresh_rate 60
    et_display_put system screen_brightness_mode 1
    et_state_set display.mode auto
    et_log OK "display: auto mode on"
    printf 'Auto display on: adaptive night mode, 120 Hz peak / 60 Hz minimum,\n'
    printf 'auto brightness, 1x animations. Use "et display set" to fine-tune.\n'
}

et_display_auto_off() {
    et_display_restore
}

et_display_brightness_auto() {
    et_display_save screen_brightness_mode "$(et_display_get system screen_brightness_mode)"
    et_display_put system screen_brightness_mode 1
    et_state_set display.mode custom
    printf 'Brightness: automatic.\n'
}

et_display_set() {
    _key=${1:-}
    _value=${2:-}
    case "$_key" in
        peak)
            et_display_save peak_refresh_rate "$(et_display_get system peak_refresh_rate)"
            case "$_value" in
                auto) et_display_del system peak_refresh_rate ;;
                60|90|120) et_display_put system peak_refresh_rate "$_value" ;;
                *) et_die "usage: et display set peak auto|60|90|120"; return 1 ;;
            esac
            ;;
        min)
            et_display_save min_refresh_rate "$(et_display_get system min_refresh_rate)"
            case "$_value" in
                auto) et_display_del system min_refresh_rate ;;
                60|90|120) et_display_put system min_refresh_rate "$_value" ;;
                *) et_die "usage: et display set min auto|60|90|120"; return 1 ;;
            esac
            ;;
        night) et_display_night "$_value" ;;
        temp) et_display_temp "$_value" ;;
        anim|animations) et_display_animations "$_value" ;;
        brightness)
            if [ "$_value" = "auto" ]; then
                et_display_brightness_auto
                return 0
            fi
            et_display_brightness "$_value"
            ;;
        color) et_display_color "$_value" ;;
        *) et_die "usage: et display set peak|min|night|temp|anim|brightness|color <value>"; return 1 ;;
    esac
    et_state_set display.mode custom
    printf 'Display custom value set: %s=%s\n' "$_key" "$_value"
}

et_display_custom() {
    et_display_save_all
    printf 'Custom display mode. Leave blank to keep the current value.\n'
    printf 'Peak Hz [auto/60/90/120] (%s): ' "$(et_display_get system peak_refresh_rate)"
    read -r _peak
    case "$_peak" in
        '') ;;
        auto) et_display_del system peak_refresh_rate ;;
        60|90|120) et_display_put system peak_refresh_rate "$_peak" ;;
        *) printf 'Ignoring invalid peak value: %s\n' "$_peak" ;;
    esac
    printf 'Minimum Hz [auto/60/90/120] (%s): ' "$(et_display_get system min_refresh_rate)"
    read -r _min
    case "$_min" in
        '') ;;
        auto) et_display_del system min_refresh_rate ;;
        60|90|120) et_display_put system min_refresh_rate "$_min" ;;
        *) printf 'Ignoring invalid minimum value: %s\n' "$_min" ;;
    esac
    printf 'Night mode [on/off/auto] (%s): ' "$(et_display_get secure ui_night_mode)"
    read -r _night
    [ -n "$_night" ] && et_display_night "$_night"
    printf 'Night temperature [2200-6500/auto] (%s): ' "$(et_display_get secure night_display_color_temperature)"
    read -r _temp
    [ -n "$_temp" ] && et_display_temp "$_temp"
    printf 'Animations [on/off/fast] (%s): ' "$(et_display_get global animator_duration_scale)"
    read -r _anim
    [ -n "$_anim" ] && et_display_animations "$_anim"
    printf 'Brightness [0-100/auto] (%s): ' "$(et_display_get system screen_brightness)"
    read -r _bright
    if [ "$_bright" = "auto" ]; then
        et_display_brightness_auto
    elif [ -n "$_bright" ]; then
        et_display_brightness "$_bright"
    fi
    printf 'Colour [vivid/natural/srgb/auto] (%s): ' "$(et_display_get secure display_color_mode)"
    read -r _color
    [ -n "$_color" ] && et_display_color "$_color"
    et_state_set display.mode custom
    printf 'Custom display mode applied. Revert with: et display restore\n'
}

et_display_oled_on() {
    et_display_save_all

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
    if [ "$(et_state_get display.mode off)" != "oled" ] && ! et_display_has_saved; then
        printf 'OLED-like mode is not on; nothing to restore.\n'
        return 0
    fi
    _night=$(et_display_saved ui_night_mode)
    et_display_restore_saved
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
    _mode=$(et_state_get display.mode off)
    case "$_mode" in
        oled) _oled=on ;;
        *) _oled=off ;;
    esac
    case "$_mode" in
        auto) _auto=on ;;
        *) _auto=off ;;
    esac
    printf 'device=%s\n' "$(et_device_profile 2>/dev/null || printf generic)"
    printf 'panel=%s\n' "$(et_device_panel 2>/dev/null || printf unknown)"
    printf 'mode=%s\n' "$_mode"
    printf 'oled=%s\n' "$_oled"
    printf 'auto=%s\n' "$_auto"
    printf 'ui_night_mode=%s\n' "$(et_display_get secure ui_night_mode)"
    printf 'night_display=%s\n' "$(et_display_get secure night_display_activated)"
    printf 'night_temp=%s\n' "$(et_display_get secure night_display_color_temperature)"
    printf 'reduce_bright=%s\n' "$(et_display_get secure reduce_bright_colors_activated)"
    printf 'color_mode=%s\n' "$(et_display_get secure display_color_mode)"
    printf 'screen_color_mode=%s\n' "$(et_display_get system screen_color_mode)"
    printf 'animator_scale=%s\n' "$(et_display_get global animator_duration_scale)"
    printf 'peak_refresh=%s\n' "$(et_display_get system peak_refresh_rate)"
    printf 'min_refresh=%s\n' "$(et_display_get system min_refresh_rate)"
    printf 'brightness=%s\n' "$(et_display_get system screen_brightness)"
    printf 'brightness_mode=%s\n' "$(et_display_get system screen_brightness_mode)"
}

et_display_restore() {
    if [ "$(et_state_get display.mode off)" != "oled" ] && ! et_display_has_saved; then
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
    auto)
        case "${2:-}" in
            on) et_display_auto_on ;;
            off) et_display_auto_off ;;
            *) et_die "usage: et display auto on|off" ;;
        esac ;;
    color) et_display_color "${2:-}" ;;
    temp) et_display_temp "${2:-}" ;;
    custom) et_display_custom ;;
    set) et_display_set "${2:-}" "${3:-}" ;;
    night) et_display_night "${2:-}" ;;
    refresh) et_display_refresh "${2:-}" ;;
    animations) et_display_animations "${2:-}" ;;
    brightness) et_display_brightness "${2:-}" ;;
    status) et_display_status ;;
    restore) et_display_restore ;;
    *) et_die "usage: et display [oled on|off|auto on|off|custom|set key value|night on|off|auto|temp 2200-6500|auto|color vivid|natural|srgb|auto|refresh auto|60|90|120|animations on|off|fast|brightness 0-100|auto|status|restore]" ;;
esac
