#!/system/bin/sh
# Reversible debloat. Default action is pm disable-user (never uninstall).
# shellcheck shell=sh
set -u

_BIN=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
# shellcheck source=et-common.sh
. "${_BIN}/et-common.sh"

ET_DEB_LOG="${ET_DATA}/debloat.log"
ET_DEB_STATE="${ET_DATA}/debloat.disabled"
ET_DEB_CATALOGS="${MODDIR}/config"
ET_DEB_INSTALLED="${ET_CACHE}/deb.installed"
ET_DEB_DISABLED="${ET_CACHE}/deb.disabled"
ET_DEB_AT="${ET_CACHE}/deb.at"
ET_DEB_STATUS="${ET_CACHE}/deb.status"
ET_DEB_STATUS_AT="${ET_CACHE}/deb.status.at"

et_deb_log() {
    et_mkdirs
    printf '%s %s\n' "$(et_now)" "$*" >>"$ET_DEB_LOG" 2>/dev/null || true
    et_log INFO "debloat: $*"
}

et_deb_protected_file() {
    _p="${ET_DEB_CATALOGS}/protected.txt"
    [ -r "$_p" ] && printf '%s' "$_p"
}

et_deb_is_protected() {
    _pkg=$1
    case "$_pkg" in
        ''|android|com.android.systemui|com.android.settings|com.android.phone) return 0 ;;
    esac
    _pf=$(et_deb_protected_file)
    if [ -n "$_pf" ]; then
        while IFS= read -r _line; do
            case "$_line" in ''|\#*) continue ;; esac
            [ "$_line" = "$_pkg" ] && return 0
        done <"$_pf"
    fi
    # Dynamic: current launcher and current IME are always protected.
    if et_have cmd; then
        _home=$(cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME 2>/dev/null | tail -n 1 | sed 's/.* //' | cut -d/ -f1)
        [ -n "$_home" ] && [ "$_home" = "$_pkg" ] && return 0
    fi
    if et_have settings; then
        _ime=$(settings get secure default_input_method 2>/dev/null | cut -d/ -f1)
        [ -n "$_ime" ] && [ "$_ime" = "$_pkg" ] && return 0
    fi
    return 1
}

et_deb_refresh() {
    et_have pm || return 1
    et_mkdirs
    pm list packages 2>/dev/null | sed 's/^package://' | sort -u >"$ET_DEB_INSTALLED"
    pm list packages -d 2>/dev/null | sed 's/^package://' | sort -u >"$ET_DEB_DISABLED"
    date +%s 2>/dev/null >"$ET_DEB_AT" || true
}

et_deb_cache_ok() {
    [ -r "$ET_DEB_INSTALLED" ] && [ -r "$ET_DEB_DISABLED" ] && [ -r "$ET_DEB_AT" ] || return 1
    _now=$(date +%s 2>/dev/null || printf '0')
    _at=$(cat "$ET_DEB_AT" 2>/dev/null || printf '0')
    et_is_number "${_now:-}" && et_is_number "${_at:-}" || return 1
    [ $((_now - _at)) -le 30 ]
}

et_deb_invalidate() {
    rm -f "$ET_DEB_AT" "$ET_DEB_STATUS" "$ET_DEB_STATUS_AT" 2>/dev/null || true
}

et_deb_installed() {
    et_deb_cache_ok || et_deb_refresh || return 1
    grep -qx "$1" "$ET_DEB_INSTALLED" 2>/dev/null
}

et_deb_disabled() {
    et_deb_cache_ok || et_deb_refresh || return 1
    grep -qx "$1" "$ET_DEB_DISABLED" 2>/dev/null
}

et_deb_risk() {
    _pkg=$1
    for _f in "${ET_DEB_CATALOGS}"/debloat-*.txt; do
        [ -r "$_f" ] || continue
        _r=$(awk -F'|' -v p="$_pkg" '$1 == p { print $2; exit }' "$_f")
        [ -n "$_r" ] && { printf '%s' "$_r"; return; }
    done
    printf 'unknown'
}

et_deb_note() {
    _pkg=$1
    for _f in "${ET_DEB_CATALOGS}"/debloat-*.txt; do
        [ -r "$_f" ] || continue
        _n=$(awk -F'|' -v p="$_pkg" '$1 == p { print $4; exit }' "$_f")
        [ -n "$_n" ] && { printf '%s' "$_n"; return; }
    done
    printf ''
}

et_deb_catalog_entries() {
    for _f in "${ET_DEB_CATALOGS}"/debloat-*.txt; do
        [ -r "$_f" ] || continue
        awk -F'|' '!/^[[:space:]]*#/ && NF >= 4 { print $1 "|" $2 "|" $3 "|" $4 }' "$_f"
    done
}

et_deb_list() {
    _mode=${1:-installed}
    case "$_mode" in
        all)
            printf 'All installed packages:\n'
            pm list packages 2>/dev/null | sed 's/^package://' | sort | while IFS= read -r _p; do
                printf '  %-55s %s\n' "$_p" "$(et_deb_risk "$_p")"
            done
            ;;
        catalog)
            printf 'Curated catalog (installed only):\n'
            et_deb_catalog_entries | while IFS='|' read -r _p _r _c _n; do
                et_deb_installed "$_p" || continue
                _mark=""
                et_deb_disabled "$_p" && _mark=" [disabled]"
                printf '  %-7s %-55s %s%s\n' "$_r" "$_p" "$_n" "$_mark"
            done
            ;;
        safe|caution|never)
            printf 'Catalog entries with risk=%s (installed only):\n' "$_mode"
            et_deb_catalog_entries | while IFS='|' read -r _p _r _c _n; do
                [ "$_r" = "$_mode" ] || continue
                et_deb_installed "$_p" || continue
                _mark=""
                et_deb_disabled "$_p" && _mark=" [disabled]"
                printf '  %-55s %s%s\n' "$_p" "$_n" "$_mark"
            done
            ;;
        *)
            printf 'Installed catalog entries:\n'
            et_deb_catalog_entries | while IFS='|' read -r _p _r _c _n; do
                et_deb_installed "$_p" || continue
                _mark=""
                et_deb_disabled "$_p" && _mark=" [disabled]"
                printf '  %-7s %-55s %s%s\n' "$_r" "$_p" "$_n" "$_mark"
            done
            ;;
    esac
}

et_deb_disable_one() {
    _pkg=$1
    _risk=$2
    if et_deb_is_protected "$_pkg"; then
        et_log WARN "debloat: refusing protected package $_pkg"
        return 1
    fi
    if [ "$_risk" = "never" ]; then
        et_log WARN "debloat: refusing never-touch package $_pkg"
        return 1
    fi
    if ! et_deb_installed "$_pkg"; then
        et_log DEBUG "debloat: $_pkg not installed"
        return 1
    fi
    if et_deb_disabled "$_pkg"; then
        et_log INFO "debloat: $_pkg already disabled"
        return 0
    fi
    et_deb_log "disable $_pkg (risk=$_risk)"
    if et_have pm; then
        pm disable-user --user 0 "$_pkg" >/dev/null 2>&1 || true
    fi
    et_deb_invalidate
    if et_deb_disabled "$_pkg"; then
        printf '%s|%s|disable\n' "$_pkg" "$(et_now)" >>"$ET_DEB_STATE" 2>/dev/null || true
        et_log OK "debloat: disabled $_pkg"
        return 0
    fi
    et_log WARN "debloat: $_pkg did not accept disable (OEM protected)"
    return 1
}

et_deb_apply() {
    _mode=${1:-safe}
    _yes=${2:-0}
    _list=""
    case "$_mode" in
        safe) _list=$(et_deb_catalog_entries | awk -F'|' '$2 == "safe" { print $1 }') ;;
        caution) _list=$(et_deb_catalog_entries | awk -F'|' '$2 == "safe" || $2 == "caution" { print $1 }') ;;
        catalog) _list=$(et_deb_catalog_entries | awk -F'|' '$2 != "never" { print $1 }') ;;
        file:*)
            _f=${_mode#file:}
            [ -r "$_f" ] || { et_die "file not found: $_f"; return 1; }
            _list=$(sed 's/#.*//' "$_f" | tr -d ' \r' | grep -v '^$')
            ;;
        pkg:*)
            _list=${_mode#pkg:}
            _list=$(printf '%s' "$_list" | tr ',' '\n')
            ;;
        *)
            et_die "unknown debloat mode: $_mode"
            return 1 ;;
    esac

    _installed=""
    for _p in $_list; do
        et_deb_installed "$_p" && _installed="${_installed} ${_p}"
    done
    _count=$(printf '%s\n' "$_installed" | wc -w | tr -d ' ')
    [ "$_count" -gt 0 ] || { printf 'Nothing to do: none of those packages are installed.\n'; return 0; }

    printf 'Will disable %s package(s):\n' "$_count"
    for _p in $_installed; do
        printf '  %-55s %s\n' "$_p" "$(et_deb_note "$_p")"
    done
    if [ "$_yes" != "1" ]; then
        printf '\nThis is reversible with: et debloat restore all\n'
        printf 'Type YES to continue: '
        read -r _ans
        [ "$_ans" = "YES" ] || { printf 'Cancelled.\n'; return 1; }
    fi

    _ok=0
    for _p in $_installed; do
        _risk=$(et_deb_risk "$_p")
        et_deb_disable_one "$_p" "$_risk" && _ok=$((_ok + 1))
    done
    printf 'Disabled %s package(s). Reboot is not required.\n' "$_ok"
}

et_deb_restore() {
    _what=${1:-all}
    if [ "$_what" = "all" ]; then
        _pkgs=""
        [ -r "$ET_DEB_STATE" ] && _pkgs=$(cut -d'|' -f1 "$ET_DEB_STATE" | sort -u)
        # Also restore anything the catalog knows and that is currently disabled.
        _pkgs="$_pkgs $(et_deb_catalog_entries | cut -d'|' -f1 | while IFS= read -r _p; do et_deb_disabled "$_p" && printf '%s ' "$_p"; done)"
    else
        _pkgs=$_what
    fi
    _ok=0
    for _p in $_pkgs; do
        [ -n "$_p" ] || continue
        et_deb_log "enable $_p"
        if et_have pm; then
            pm enable --user 0 "$_p" >/dev/null 2>&1 || true
        fi
        et_deb_invalidate
        if et_deb_disabled "$_p"; then
            if et_have cmd; then
                cmd package install-existing --user 0 "$_p" >/dev/null 2>&1 || true
            fi
        fi
        if ! et_deb_disabled "$_p"; then
            _ok=$((_ok + 1))
            et_log OK "debloat: enabled $_p"
        fi
    done
    [ -r "$ET_DEB_STATE" ] && : >"$ET_DEB_STATE"
    printf 'Enabled %s package(s).\n' "$_ok"
}

et_deb_uninstall() {
    _pkg=$1
    _yes=${2:-0}
    et_deb_is_protected "$_pkg" && { et_die "protected package: $_pkg"; return 1; }
    et_deb_installed "$_pkg" || { printf 'Not installed: %s\n' "$_pkg"; return 1; }
    if [ "$_yes" != "1" ]; then
        printf 'Permanently remove %s for user 0? (APK stays in /system, data is kept)\n' "$_pkg"
        printf 'Type YES to continue: '
        read -r _ans
        [ "$_ans" = "YES" ] || { printf 'Cancelled.\n'; return 1; }
    fi
    et_deb_log "uninstall-user $_pkg"
    if et_have pm; then
        pm uninstall -k --user 0 "$_pkg" >/dev/null 2>&1 || true
    fi
    et_deb_invalidate
    printf 'Removed %s for user 0. Restore with: cmd package install-existing --user 0 %s\n' "$_pkg" "$_pkg"
}

# Force-stop background bloat without disabling it. Never touches the foreground.
et_deb_bgstop() {
    _n=0
    for _p in $(et_deb_catalog_entries | awk -F'|' '$2 == "safe" { print $1 }'); do
        et_deb_installed "$_p" || continue
        if et_have am; then
            am force-stop "$_p" 2>/dev/null || true
            _n=$((_n + 1))
        fi
    done
    if et_have am; then
        am kill-all 2>/dev/null || true
    fi
    et_log OK "debloat: force-stopped $_n background bloat package(s) and killed cached processes"
    printf 'Stopped background bloat: %s package(s).\n' "$_n"
}

et_deb_status() {
    _now=$(date +%s 2>/dev/null || printf '0')
    _at=$(cat "$ET_DEB_STATUS_AT" 2>/dev/null || printf '0')
    if [ -r "$ET_DEB_STATUS" ] && et_is_number "${_now:-}" && et_is_number "${_at:-}" &&
        [ $((_now - _at)) -le 300 ]; then
        cat "$ET_DEB_STATUS"
        return 0
    fi
    _installed=0
    _disabled=0
    _catalog=0
    for _p in $(et_deb_catalog_entries | cut -d'|' -f1); do
        _catalog=$((_catalog + 1))
        if et_deb_installed "$_p"; then _installed=$((_installed + 1)); fi
        if et_deb_disabled "$_p"; then _disabled=$((_disabled + 1)); fi
    done
    et_mkdirs
    printf 'catalog=%s installed=%s disabled=%s\nlog=%s\n' \
        "$_catalog" "$_installed" "$_disabled" "$ET_DEB_LOG" >"$ET_DEB_STATUS.tmp" 2>/dev/null || true
    mv "$ET_DEB_STATUS.tmp" "$ET_DEB_STATUS" 2>/dev/null || true
    printf '%s\n' "${_now:-0}" >"$ET_DEB_STATUS_AT" 2>/dev/null || true
    cat "$ET_DEB_STATUS" 2>/dev/null || printf 'catalog=%s installed=%s disabled=%s\nlog=%s\n' \
        "$_catalog" "$_installed" "$_disabled" "$ET_DEB_LOG"
}

et_deb_search() {
    _q=$1
    et_deb_catalog_entries | while IFS='|' read -r _p _r _c _n; do
        case "$_p $_n $_c" in
            *"$_q"*) et_deb_installed "$_p" && printf '  %-7s %-55s %s\n' "$_r" "$_p" "$_n" ;;
        esac
    done
}

et_deb_pick() {
    printf 'Installed catalog packages:\n'
    _i=0
    _tmp="${ET_CACHE}/debloat.pick"
    : >"$_tmp"
    et_deb_catalog_entries | while IFS='|' read -r _p _r _c _n; do
        [ "$_r" = "never" ] && continue
        et_deb_installed "$_p" || continue
        et_deb_disabled "$_p" && continue
        _i=$((_i + 1))
        printf '%s|%s\n' "$_i" "$_p" >>"$_tmp"
        printf '  %3s) %-55s %s\n' "$_i" "$_p" "$_n"
    done
    [ -s "$_tmp" ] || { printf 'No candidates.\n'; return 0; }
    printf 'Enter numbers separated by spaces (empty to cancel): '
    read -r _nums
    [ -n "$_nums" ] || return 0
    for _n in $_nums; do
        _p=$(awk -F'|' -v n="$_n" '$1 == n { print $2 }' "$_tmp")
        [ -n "$_p" ] && et_deb_disable_one "$_p" "$(et_deb_risk "$_p")"
    done
}

case "${1:-status}" in
    list) et_deb_list "${2:-installed}" ;;
    apply) et_deb_apply "${2:-safe}" "${3:-0}" ;;
    restore) et_deb_restore "${2:-all}" ;;
    uninstall) et_deb_uninstall "${2:-}" "${3:-0}" ;;
    bgstop) et_deb_bgstop ;;
    status) et_deb_status ;;
    search) et_deb_search "${2:-}" ;;
    pick) et_deb_pick ;;
    risk) et_deb_risk "${2:-}" ;;
    *) et_die "unknown debloat command: $1" ;;
esac
