#!/system/bin/sh
# Terminal UI used by the Magisk Action button.
# shellcheck shell=sh
set -u

_BIN=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
# shellcheck source=et-common.sh
. "${_BIN}/et-common.sh"

C_R=$(printf '\033[0m')
C_B=$(printf '\033[1m')
C_GRN=$(printf '\033[32m')
C_CYA=$(printf '\033[36m')

et_ui_clear() {
    printf '\033[2J\033[H'
}

et_ui_pause() {
    printf '\nPress Enter to continue...'
    read -r _x
}

et_ui_header() {
    et_config_load
    _temp=$(et_temp_max)
    _bat=$(et_battery_pct)
    _fg=$(et_foreground_package)
    _game=no
    [ -n "$_fg" ] && et_is_game "$_fg" && _game=yes
    printf '%s%s %s%s  %s\n' "$C_B" "$ET_NAME" "$ET_VERSION" "$C_R" "$(et_soc_name)"
    printf '%sROM%s %s   %sroot%s %s   %sprofile%s %s\n' \
        "$C_CYA" "$C_R" "$(et_rom_name)" "$C_CYA" "$C_R" "$(et_root_name)" "$C_CYA" "$C_R" "$PROFILE"
    printf '%seffective%s %s/%s %s%%   %stemp%s %sC   %sbattery%s %s%%   %sgame%s %s\n' \
        "$C_CYA" "$C_R" "$(et_state_get effective.profile '?')" "$(et_state_get effective.state '?')" \
        "$(et_state_get effective.cap '?')" "$C_CYA" "$C_R" "$_temp" "$C_CYA" "$C_R" "$_bat" "$C_CYA" "$C_R" "$_game"
    printf '%s\n' '------------------------------------------------------------'
}

et_ui_main() {
    while :; do
        et_ui_clear
        et_ui_header
        printf '  1) Performance   full power (max CPU/GPU)\n'
        printf '  2) Smart         idle saves, apps 85%%, game 100%%  %s(recommended)%s\n' "$C_GRN" "$C_R"
        printf '  3) Balanced      idle saves, apps 70%%, game 100%%\n'
        printf '  4) Battery       cap 50%%, powersave\n'
        printf '  5) Gaming        game 100%%, lighter idle\n'
        printf '  6) Custom caps\n'
        printf '%s\n' '------------------------------------------------------------'
        printf '  7) Free RAM now (safe background kill)\n'
        printf '  8) Debloat\n'
        printf '  9) iPhone-style font / emoji\n'
        printf ' 10) Dynamic Island\n'
        printf ' 11) Iris AI\n'
        printf ' 12) Compatibility report\n'
        printf ' 13) Restore stock values and stop\n'
        printf ' 14) Self-test\n'
        printf ' 15) Open WebUI in browser\n'
        printf ' 16) Screen / display modes\n'
        printf ' 17) Tweaks & status (CPU/GPU/RAM/battery/thermal)\n'
        printf ' 18) Device compatibility check\n'
        printf ' 19) Optimize now (Smart + auto GPU + auto display)\n'
        printf ' 20) Updates (check / download / install / auto)\n'
        printf '  0) Exit\n'
        printf '\nchoice> '
        read -r _c || break
        case "$_c" in
            1) sh "${_BIN}/et" profile performance; et_ui_pause ;;
            2) sh "${_BIN}/et" profile smart; et_ui_pause ;;
            3) sh "${_BIN}/et" profile balanced; et_ui_pause ;;
            4) sh "${_BIN}/et" profile battery; et_ui_pause ;;
            5) sh "${_BIN}/et" profile gaming; et_ui_pause ;;
            6) et_ui_custom ;;
            7) sh "${_BIN}/et-ram.sh" free; et_ui_pause ;;
            8) et_ui_debloat ;;
            9) et_ui_font ;;
            10) et_ui_island ;;
            11) et_ui_iris ;;
            12) sh "${_BIN}/et-detect.sh" report; et_ui_pause ;;
            13)
                printf 'Restore every tweak and stop the daemon? [y/N]: '
                read -r _a
                case "$_a" in [Yy]*) sh "${_BIN}/et" restore ;; *) printf 'Cancelled.\n' ;; esac
                et_ui_pause ;;
            14) sh "${_BIN}/et" selftest; et_ui_pause ;;
            15) sh "${_BIN}/et-webui.sh"; et_ui_pause ;;
            16) et_ui_display ;;
            17) et_ui_tweaks ;;
            18) sh "${_BIN}/et-detect.sh" device-check; et_ui_pause ;;
            19)
                printf 'Apply Smart profile, auto switching, auto GPU and auto display? [y/N]: '
                read -r _a
                case "$_a" in [Yy]*) sh "${_BIN}/et" optimize; et_ui_pause ;; *) printf 'Cancelled.\n'; et_ui_pause ;; esac ;;
            20) et_ui_update ;;
            0|q|Q) break ;;
            *) ;;
        esac
    done
}

et_ui_custom() {
    et_ui_clear
    et_config_load
    printf 'Custom caps (percent of the kernel maximum)\n\n'
    printf 'Idle [%s]: ' "$CUSTOM_IDLE_CAP"; read -r _i
    printf 'Normal app [%s]: ' "$CUSTOM_LOAD_CAP"; read -r _l
    printf 'Game [%s]: ' "$CUSTOM_GAME_CAP"; read -r _g
    sh "${_BIN}/et" custom "${_i:-$CUSTOM_IDLE_CAP}" "${_l:-$CUSTOM_LOAD_CAP}" "${_g:-$CUSTOM_GAME_CAP}"
    et_ui_pause
}

et_ui_debloat() {
    while :; do
        et_ui_clear
        et_ui_header
        printf 'Debloat (default action is reversible disable)\n\n'
        printf '  1) List installed safe packages\n'
        printf '  2) List full catalog\n'
        printf '  3) Disable all safe packages\n'
        printf '  4) Disable safe + caution packages\n'
        printf '  5) Pick packages interactively\n'
        printf '  6) Restore everything\n'
        printf '  7) Search catalog\n'
        printf '  8) Stop background bloat (no disable)\n'
        printf '  0) Back\n\nchoice> '
        read -r _c || return
        case "$_c" in
            1) sh "${_BIN}/et-debloat.sh" list safe; et_ui_pause ;;
            2) sh "${_BIN}/et-debloat.sh" list catalog; et_ui_pause ;;
            3) sh "${_BIN}/et-debloat.sh" apply safe; et_ui_pause ;;
            4) sh "${_BIN}/et-debloat.sh" apply caution; et_ui_pause ;;
            5) sh "${_BIN}/et-debloat.sh" pick; et_ui_pause ;;
            6) sh "${_BIN}/et-debloat.sh" restore all; et_ui_pause ;;
            7) printf 'search> '; read -r _q; sh "${_BIN}/et-debloat.sh" search "$_q"; et_ui_pause ;;
            8) sh "${_BIN}/et-debloat.sh" bgstop; et_ui_pause ;;
            0) return ;;
        esac
    done
}

et_ui_font() {
    while :; do
        et_ui_clear
        et_ui_header
        printf 'Font and emoji\n\n'
        printf '  1) Apply Inter (open SF-like font)\n'
        printf '  2) Apply a custom TTF/OTF file\n'
        printf '  3) Apply Twemoji (open emoji)\n'
        printf '  4) Apply a custom Android emoji font\n'
        printf '  5) Remove font overlay\n'
        printf '  6) Remove emoji overlay\n'
        printf '  7) Status\n'
        printf '  0) Back\n\nchoice> '
        read -r _c || return
        case "$_c" in
            1) sh "${_BIN}/et-font.sh" apply inter; et_ui_pause ;;
            2) printf 'Path to TTF/OTF: '; read -r _f; sh "${_BIN}/et-font.sh" apply custom "$_f"; et_ui_pause ;;
            3) sh "${_BIN}/et-font.sh" emoji twemoji; et_ui_pause ;;
            4) printf 'Path to Android-compatible emoji font: '; read -r _f; sh "${_BIN}/et-font.sh" emoji custom "$_f"; et_ui_pause ;;
            5) sh "${_BIN}/et-font.sh" restore; et_ui_pause ;;
            6) sh "${_BIN}/et-font.sh" emoji off; et_ui_pause ;;
            7) sh "${_BIN}/et-font.sh" status; et_ui_pause ;;
            0) return ;;
        esac
    done
}

et_ui_island() {
    while :; do
        et_ui_clear
        et_ui_header
        printf 'Dynamic Island (built-in EnreZ Island)\n\n'
        printf '  1) Install / repair (bundled, no download)\n'
        printf '  2) Start\n'
        printf '  3) Stop\n'
        printf '  4) Open app\n'
        printf '  5) Status\n'
        printf '  6) Uninstall built-in island\n'
        printf '  7) Install SmartIsland (optional download)\n'
        printf '  8) Uninstall SmartIsland\n'
        printf '  0) Back\n\nchoice> '
        read -r _c || return
        case "$_c" in
            1) sh "${_BIN}/et-island.sh" install enrez; et_ui_pause ;;
            2) sh "${_BIN}/et-island.sh" start; et_ui_pause ;;
            3) sh "${_BIN}/et-island.sh" stop; et_ui_pause ;;
            4) sh "${_BIN}/et-island.sh" open enrez; et_ui_pause ;;
            5) sh "${_BIN}/et-island.sh" status; et_ui_pause ;;
            6) sh "${_BIN}/et-island.sh" uninstall enrez; et_ui_pause ;;
            7) sh "${_BIN}/et-island.sh" install smartisland; et_ui_pause ;;
            8) sh "${_BIN}/et-island.sh" uninstall smartisland; et_ui_pause ;;
            0) return ;;
        esac
    done
}

et_ui_display() {
    while :; do
        et_ui_clear
        et_ui_header
        printf 'Screen / display modes\n\n'
        printf '  1) OLED-like mode on\n'
        printf '  2) OLED-like mode off\n'
        printf '  3) Auto display on\n'
        printf '  4) Auto display off\n'
        printf '  5) Custom display wizard\n'
        printf '  6) Night light on\n'
        printf '  7) Night light off\n'
        printf '  8) Night light auto\n'
        printf '  9) Refresh 60 Hz\n'
        printf ' 10) Refresh 90 Hz\n'
        printf ' 11) Refresh 120 Hz\n'
        printf ' 12) Refresh auto\n'
        printf ' 13) Colour vivid\n'
        printf ' 14) Colour natural\n'
        printf ' 15) Colour sRGB\n'
        printf ' 16) Colour auto\n'
        printf ' 17) Warm colour 3400 K\n'
        printf ' 18) Cool colour 5000 K\n'
        printf ' 19) Colour temperature auto\n'
        printf ' 20) Animations off\n'
        printf ' 21) Animations fast (0.5x)\n'
        printf ' 22) Animations on\n'
        printf ' 23) Brightness\n'
        printf ' 24) Status\n'
        printf ' 25) Restore saved display\n'
        printf '  0) Back\n\nchoice> '
        read -r _c || return
        case "$_c" in
            1) sh "${_BIN}/et-display.sh" oled on; et_ui_pause ;;
            2) sh "${_BIN}/et-display.sh" oled off; et_ui_pause ;;
            3) sh "${_BIN}/et-display.sh" auto on; et_ui_pause ;;
            4) sh "${_BIN}/et-display.sh" auto off; et_ui_pause ;;
            5) sh "${_BIN}/et-display.sh" custom; et_ui_pause ;;
            6) sh "${_BIN}/et-display.sh" night on; et_ui_pause ;;
            7) sh "${_BIN}/et-display.sh" night off; et_ui_pause ;;
            8) sh "${_BIN}/et-display.sh" night auto; et_ui_pause ;;
            9) sh "${_BIN}/et-display.sh" refresh 60; et_ui_pause ;;
            10) sh "${_BIN}/et-display.sh" refresh 90; et_ui_pause ;;
            11) sh "${_BIN}/et-display.sh" refresh 120; et_ui_pause ;;
            12) sh "${_BIN}/et-display.sh" refresh auto; et_ui_pause ;;
            13) sh "${_BIN}/et-display.sh" color vivid; et_ui_pause ;;
            14) sh "${_BIN}/et-display.sh" color natural; et_ui_pause ;;
            15) sh "${_BIN}/et-display.sh" color srgb; et_ui_pause ;;
            16) sh "${_BIN}/et-display.sh" color auto; et_ui_pause ;;
            17) sh "${_BIN}/et-display.sh" temp 3400; et_ui_pause ;;
            18) sh "${_BIN}/et-display.sh" temp 5000; et_ui_pause ;;
            19) sh "${_BIN}/et-display.sh" temp auto; et_ui_pause ;;
            20) sh "${_BIN}/et-display.sh" animations off; et_ui_pause ;;
            21) sh "${_BIN}/et-display.sh" animations fast; et_ui_pause ;;
            22) sh "${_BIN}/et-display.sh" animations on; et_ui_pause ;;
            23) printf 'brightness 0-100 (blank = auto)> '; read -r _b; sh "${_BIN}/et-display.sh" set brightness "${_b:-auto}"; et_ui_pause ;;
            24) sh "${_BIN}/et-display.sh" status; et_ui_pause ;;
            25) sh "${_BIN}/et-display.sh" restore; et_ui_pause ;;
            0) return ;;
        esac
    done
}

et_ui_tweaks() {
    while :; do
        et_ui_clear
        et_ui_header
        printf 'Tweaks and live status\n\n'
        printf '  1) CPU status\n'
        printf '  2) GPU status\n'
        printf '  3) GPU mode (auto/max/min/10-100)\n'
        printf '  4) Vulkan HWUI on/off/status\n'
        printf '  5) RAM status\n'
        printf '  6) Free RAM now\n'
        printf '  7) Trim filesystems (fstrim)\n'
        printf '  8) ZRAM status\n'
        printf '  9) Battery status\n'
        printf ' 10) Thermal status\n'
        printf ' 11) Thermal relax on/off\n'
        printf ' 12) Auto switch on/off\n'
        printf ' 13) Re-apply current profile\n'
        printf ' 14) Optimize now (Smart + auto GPU + auto display)\n'
        printf ' 15) Demand detection on/off\n'
        printf '  0) Back\n\nchoice> '
        read -r _c || return
        case "$_c" in
            1) sh "${_BIN}/et-cpu.sh" status; et_ui_pause ;;
            2) sh "${_BIN}/et-gpu.sh" status; et_ui_pause ;;
            3)
                printf 'GPU mode [auto/max/min/10-100]: '
                read -r _m
                sh "${_BIN}/et" gpu-mode "$_m"; et_ui_pause ;;
            4)
                printf 'Vulkan [on/off/status]: '
                read -r _v
                sh "${_BIN}/et" vulkan "$_v"; et_ui_pause ;;
            5) sh "${_BIN}/et-ram.sh" status; et_ui_pause ;;
            6) sh "${_BIN}/et-ram.sh" free; et_ui_pause ;;
            7) sh "${_BIN}/et-ram.sh" trim; et_ui_pause ;;
            8) sh "${_BIN}/et-ram.sh" zram; et_ui_pause ;;
            9) sh "${_BIN}/et-battery.sh" status; et_ui_pause ;;
            10) sh "${_BIN}/et-thermal.sh" status; et_ui_pause ;;
            11)
                printf 'Thermal relax [on/off/status]: '
                read -r _r
                sh "${_BIN}/et-thermal.sh" relax "$_r"; et_ui_pause ;;
            12)
                printf 'Auto switch [on/off]: '
                read -r _a
                sh "${_BIN}/et" autoswitch "$_a"; et_ui_pause ;;
            13) sh "${_BIN}/et" apply; et_ui_pause ;;
            14) sh "${_BIN}/et" optimize; et_ui_pause ;;
            15)
                printf 'Demand detection [on/off]: '
                read -r _d
                case "$_d" in
                    on) sh "${_BIN}/et" demand on; et_ui_pause ;;
                    off) sh "${_BIN}/et" demand off; et_ui_pause ;;
                    *) printf 'Use on or off.\n'; et_ui_pause ;;
                esac ;;
            0) return ;;
        esac
    done
}

et_ui_update() {
    while :; do
        et_ui_clear
        et_ui_header
        sh "${_BIN}/et" update status
        printf '\n  1) Check now\n'
        printf '  2) Download latest ZIP\n'
        printf '  3) Download and install\n'
        printf '  4) Auto update check on/off\n'
        printf '  5) Auto install on/off\n'
        printf '  6) Status\n'
        printf '  0) Back\n\nchoice> '
        read -r _c || return
        case "$_c" in
            1) sh "${_BIN}/et" update check; et_ui_pause ;;
            2) sh "${_BIN}/et" update download; et_ui_pause ;;
            3) sh "${_BIN}/et" update install; et_ui_pause ;;
            4)
                printf 'Auto update [on/off]: '
                read -r _u
                sh "${_BIN}/et" update auto "$_u"; et_ui_pause ;;
            5)
                printf 'Auto install [on/off]: '
                read -r _u
                sh "${_BIN}/et" update install-auto "$_u"; et_ui_pause ;;
            6) sh "${_BIN}/et" update status; et_ui_pause ;;
            0) return ;;
        esac
    done
}

et_ui_iris() {
    while :; do
        et_ui_clear
        et_ui_header
        printf 'Iris AI (DeepSeek local default, on-demand, no background process)\n\n'
        printf '  1) Setup / change provider\n'
        printf '  2) Chat\n'
        printf '  3) Status\n'
        printf '  4) One question\n'
        printf '  5) Reset history\n'
        printf '  0) Back\n\nchoice> '
        read -r _c || return
        case "$_c" in
            1) sh "${_BIN}/iris" setup; et_ui_pause ;;
            2) sh "${_BIN}/iris" chat ;;
            3) sh "${_BIN}/iris" status; et_ui_pause ;;
            4) printf 'question> '; read -r _q; sh "${_BIN}/iris" ask "$_q"; et_ui_pause ;;
            5) sh "${_BIN}/iris" reset; et_ui_pause ;;
            0) return ;;
        esac
    done
}

if [ ! -t 0 ]; then
    sh "${_BIN}/et" status
    exit 0
fi
et_ui_main
