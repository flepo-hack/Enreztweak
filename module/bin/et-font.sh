#!/system/bin/sh
# Font and emoji overlays. Opt-in only; everything is reversible.
# shellcheck shell=sh
set -u

_BIN=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
# shellcheck source=et-common.sh
. "${_BIN}/et-common.sh"

ET_FONT_ASSETS="${MODDIR}/assets/fonts"
ET_FONT_STATE="${ET_DATA}/font.pack"
ET_FONT_TARGETS="${ET_DATA}/font.targets"
ET_EMOJI_STATE="${ET_DATA}/emoji.pack"

et_font_weight_file() {
    _w=${1:-400}
    _style=${2:-normal}
    case "$_w" in
        ''|*[!0-9]*) _w=400 ;;
    esac
    if [ "$_w" -le 150 ]; then _base=Thin
    elif [ "$_w" -le 350 ]; then _base=Light
    elif [ "$_w" -le 450 ]; then _base=Regular
    elif [ "$_w" -le 550 ]; then _base=Medium
    elif [ "$_w" -le 650 ]; then _base=SemiBold
    elif [ "$_w" -le 800 ]; then _base=Bold
    else _base=Black
    fi
    if [ "$_style" = "italic" ]; then
        case "$_base" in
            Regular) printf '%s' "Inter-Regular-Italic.ttf" ;;
            *) printf '%s' "Inter-${_base}-Italic.ttf" ;;
        esac
    else
        printf '%s' "Inter-${_base}.ttf"
    fi
}

# Parse the active sans-serif family from fonts.xml.
et_font_targets() {
    _xml=$(et_p /system/etc/fonts.xml)
    if [ -r "$_xml" ]; then
        awk '
            /<family[^>]*name="[^"]*sans[^"]*"/ { infam=1 }
            infam && /<font/ {
                w="400"; st="normal"; f=""
                line=$0
                if (match(line, /weight="[0-9]+"/)) {
                    w=substr(line, RSTART+8, RLENGTH-9)
                }
                if (line ~ /style="italic"/) st="italic"
                if (match(line, />[^<]+</)) {
                    f=substr(line, RSTART+1, RLENGTH-2)
                    gsub(/[[:space:]]/, "", f)
                    if (f != "") print f "|" w "|" st
                }
            }
            infam && /<\/family>/ { infam=0 }
        ' "$_xml"
    fi
    # Fallbacks for ROMs that hide fonts.xml or use a vendor font.
    for _f in \
        Roboto-Regular.ttf Roboto-Medium.ttf Roboto-Bold.ttf Roboto-Light.ttf \
        Roboto-Thin.ttf Roboto-Black.ttf Roboto-Italic.ttf Roboto-BoldItalic.ttf \
        Roboto-MediumItalic.ttf Roboto-LightItalic.ttf Roboto-ThinItalic.ttf \
        Roboto-BlackItalic.ttf RobotoCondensed-Regular.ttf RobotoCondensed-Bold.ttf \
        OnePlusSans-Regular.ttf OnePlusSans-Medium.ttf OnePlusSans-Bold.ttf \
        OnePlusSans-Light.ttf OPPOSans-Regular.ttf OPPOSans-Medium.ttf \
        OPPOSans-Bold.ttf ColorOSans-Regular.ttf MiSans-Regular.ttf MiSans-Bold.ttf; do
        printf '%s|400|normal\n' "$_f"
    done
}

et_font_targets_clean() {
    et_font_targets | sort -u | while IFS='|' read -r _f _w _s; do
        case "$_f" in
            *CJK*|*Emoji*|*Mono*|*Serif*|*Symbol*|*Dingbat*|*Math*|*Music*|*Arabic*|*Hebrew*|*Thai*|*Devanagari*|*Bengali*|*Tamil*|*Telugu*|*Kannada*|*Malayalam*|*Gujarati*|*Gurmukhi*|*Oriya*|*Sinhala*|*Khmer*|*Lao*|*Myanmar*|*Ethiopic*|*Armenian*|*Georgian*|*Tibetan*) continue ;;
            *.ttf|*.otf)
                _exists=0
                for _part in system product system_ext vendor; do
                    [ -e "$(et_p "/${_part}/fonts/${_f}")" ] && _exists=1
                done
                [ "$_exists" = 1 ] && printf '%s|%s|%s\n' "$_f" "$_w" "$_s" ;;
        esac
    done
}

et_font_partition_for() {
    _name=$1
    if [ -e "$(et_p "/system/fonts/${_name}")" ]; then printf 'system'; return; fi
    if [ -e "$(et_p "/product/fonts/${_name}")" ]; then printf 'product'; return; fi
    if [ -e "$(et_p "/system_ext/fonts/${_name}")" ]; then printf 'system_ext'; return; fi
    if [ -e "$(et_p "/vendor/fonts/${_name}")" ]; then printf 'vendor'; return; fi
    printf 'system'
}

et_font_remove_targets() {
    _list=$1
    _removed=${_removed:-0}
    [ -r "$_list" ] || return 0
    while IFS='|' read -r _part _target; do
        [ -n "$_target" ] || continue
        _f="${MODDIR}/${_part}/fonts/${_target}"
        [ -e "$_f" ] && { rm -f "$_f" 2>/dev/null || true; _removed=$((_removed + 1)); }
    done <"$_list"
    rm -f "$_list" 2>/dev/null || true
}

et_font_apply_pack() {
    _pack=$1
    _src=${2:-}
    et_mkdirs
    case "$_pack" in
        inter)
            _dir="${ET_FONT_ASSETS}/inter"
            [ -d "$_dir" ] || { et_die "font assets missing: $_dir"; return 1; }
            ;;
        custom|apple)
            [ -n "$_src" ] && [ -r "$_src" ] || { et_die "usage: et font apply apple /path/to/SF-Pro.otf"; return 1; }
            if grep -a -q 'sbix' "$_src" 2>/dev/null; then
                et_die "this is an Apple Color Emoji sbix font; use tools/convert-apple-emoji.sh first"
                return 1
            fi
            _dir="${ET_CACHE}/fontpack"
            rm -rf "$_dir"; mkdir -p "$_dir"
            for _w in Thin Light Regular Medium SemiBold Bold Black; do
                cp -f "$_src" "${_dir}/Inter-${_w}.ttf" 2>/dev/null || true
            done
            for _w in Thin Light Regular Medium SemiBold Bold Black; do
                cp -f "$_src" "${_dir}/Inter-${_w}-Italic.ttf" 2>/dev/null || true
            done
            ;;
        *) et_die "unknown font pack: $_pack"; return 1 ;;
    esac

    et_font_remove_targets "$ET_FONT_TARGETS"
    _count=0
    _tmp="${ET_FONT_TARGETS}.new"
    : >"$_tmp" 2>/dev/null || true
    while IFS='|' read -r _target _weight _style; do
        [ -n "$_target" ] || continue
        _file=$(et_font_weight_file "$_weight" "$_style")
        [ -r "${_dir}/${_file}" ] || _file=Inter-Regular.ttf
        [ -r "${_dir}/${_file}" ] || continue
        _part=$(et_font_partition_for "$_target")
        _out="${MODDIR}/${_part}/fonts/${_target}"
        mkdir -p "$(dirname "$_out")"
        cp -f "${_dir}/${_file}" "$_out" 2>/dev/null || continue
        chmod 644 "$_out" 2>/dev/null || true
        printf '%s|%s\n' "$_part" "$_target" >>"$_tmp"
        _count=$((_count + 1))
    done <<EOF
$(et_font_targets_clean)
EOF

    if [ "$_count" -eq 0 ]; then
        rm -f "$_tmp" 2>/dev/null || true
        et_die "no font targets found; your ROM may not use a standard sans-serif family"
        return 1
    fi
    mv -f "$_tmp" "$ET_FONT_TARGETS" 2>/dev/null || true
    printf '%s\n' "$_pack" >"$ET_FONT_STATE" 2>/dev/null || true
    et_log OK "font: applied ${_pack} to ${_count} file(s); reboot required"
    printf 'Applied %s to %s font file(s). Reboot to see it.\n' "$_pack" "$_count"
}

et_font_restore() {
    _removed=0
    et_font_remove_targets "$ET_FONT_TARGETS"
    # Fallback for installs that predate the target list: remove every current
    # sans-serif target, but leave emoji files alone.
    while IFS='|' read -r _target _weight _style; do
        [ -n "$_target" ] || continue
        for _part in system product system_ext vendor; do
            _f="${MODDIR}/${_part}/fonts/${_target}"
            [ -e "$_f" ] && { rm -f "$_f" 2>/dev/null || true; _removed=$((_removed + 1)); }
        done
    done <<EOF
$(et_font_targets_clean)
EOF
    for _part in system product system_ext vendor; do
        rmdir "${MODDIR}/${_part}/fonts" 2>/dev/null || true
        rmdir "${MODDIR}/${_part}" 2>/dev/null || true
    done
    rm -f "$ET_FONT_STATE" 2>/dev/null || true
    et_log OK "font: removed overlays (${_removed} files)"
    printf 'Removed %s font overlay file(s). Reboot to restore the stock font.\n' "$_removed"
}

et_emoji_apply() {
    _pack=$1
    _src=${2:-}
    et_mkdirs
    case "$_pack" in
        twemoji)
            _src="${ET_FONT_ASSETS}/emoji/Twemoji.Mozilla.ttf"
            ;;
        apple|custom)
            [ -n "$_src" ] && [ -r "$_src" ] || { et_die "usage: et emoji apple /path/to/AndroidColorEmoji.ttf"; return 1; }
            if grep -a -q 'sbix' "$_src" 2>/dev/null; then
                et_die "AppleColorEmoji.ttf is sbix; convert it with tools/convert-apple-emoji.sh on a PC first"
                return 1
            fi
            ;;
        off)
            et_emoji_restore
            return 0
            ;;
        *) et_die "unknown emoji pack: $_pack"; return 1 ;;
    esac
    [ -r "$_src" ] || { et_die "emoji font not found: $_src"; return 1; }

    et_emoji_restore >/dev/null 2>&1 || true
    _count=0
    for _target in NotoColorEmoji.ttf NotoColorEmojiLegacy.ttf SamsungColorEmoji.ttf; do
        for _part in system product system_ext vendor; do
            [ -e "$(et_p "/${_part}/fonts/${_target}")" ] || continue
            _out="${MODDIR}/${_part}/fonts/${_target}"
            mkdir -p "$(dirname "$_out")"
            cp -f "$_src" "$_out" 2>/dev/null || continue
            chmod 644 "$_out" 2>/dev/null || true
            _count=$((_count + 1))
        done
    done
    if [ "$_count" -eq 0 ]; then
        # Most ROMs have NotoColorEmoji; create the overlay anyway.
        mkdir -p "${MODDIR}/system/fonts"
        cp -f "$_src" "${MODDIR}/system/fonts/NotoColorEmoji.ttf" 2>/dev/null || true
        _count=1
    fi
    printf '%s\n' "$_pack" >"$ET_EMOJI_STATE" 2>/dev/null || true
    et_log OK "emoji: applied ${_pack} to ${_count} file(s); reboot required"
    printf 'Applied %s emoji to %s file(s). Reboot to see it.\n' "$_pack" "$_count"
    if [ "$_pack" = "apple" ]; then
        printf 'Note: Apple Color Emoji is proprietary. This module never bundles it.\n'
        printf 'The file must be an Android-compatible CBDT/COLR conversion you are allowed to use.\n'
    fi
}

et_emoji_restore() {
    _n=0
    for _part in system product system_ext vendor; do
        for _target in NotoColorEmoji.ttf NotoColorEmojiLegacy.ttf SamsungColorEmoji.ttf; do
            _f="${MODDIR}/${_part}/fonts/${_target}"
            [ -e "$_f" ] && { rm -f "$_f"; _n=$((_n + 1)); }
        done
        rmdir "${MODDIR}/${_part}/fonts" 2>/dev/null || true
        rmdir "${MODDIR}/${_part}" 2>/dev/null || true
    done
    rm -f "$ET_EMOJI_STATE" 2>/dev/null || true
    printf 'Removed %s emoji overlay file(s). Reboot to restore.\n' "$_n"
}

et_font_status() {
    printf 'font_pack=%s\n' "$([ -r "$ET_FONT_STATE" ] && cat "$ET_FONT_STATE" || printf 'none')"
    printf 'emoji_pack=%s\n' "$([ -r "$ET_EMOJI_STATE" ] && cat "$ET_EMOJI_STATE" || printf 'none')"
    for _part in system product system_ext vendor; do
        _d="${MODDIR}/${_part}/fonts"
        [ -d "$_d" ] && find "$_d" -type f 2>/dev/null | while IFS= read -r _f; do printf '  %s\n' "${_f#"$MODDIR"/}"; done
    done
}

case "${1:-status}" in
    apply) et_font_apply_pack "${2:-inter}" "${3:-}" ;;
    apple) et_font_apply_pack apple "${2:-}" ;;
    restore) et_font_restore ;;
    emoji) et_emoji_apply "${2:-twemoji}" "${3:-}" ;;
    emoji-restore) et_emoji_restore ;;
    status) et_font_status ;;
    targets) et_font_targets_clean ;;
    *) et_die "unknown font command: $1" ;;
esac
