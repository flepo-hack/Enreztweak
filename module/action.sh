#!/system/bin/sh
# Magisk Action button entry point.
# shellcheck shell=sh
MODDIR=${0%/*}

case "${1:-}" in
    api)
        shift
        exec sh "$MODDIR/bin/et" api "$@"
        ;;
    webui)
        exec sh "$MODDIR/bin/et-webui.sh"
        ;;
    *)
        # KernelSU / WebUI X users usually get the WebUI natively. If a standalone
        # WebUI host is installed, open it; otherwise use the terminal menu.
        if [ -n "${KSU:-}" ] || [ -n "${MAGISKTMP:-}" ]; then
            if et_pm=$(command -v pm 2>/dev/null); then
                if $et_pm path io.github.a13e300.ksuwebui >/dev/null 2>&1; then
                    am start -n io.github.a13e300.ksuwebui/.WebUIActivity -e id enreztweak -e name "EnreZ Tweaks" >/dev/null 2>&1 && exit 0
                fi
                if $et_pm path com.dergoogler.mmrl.wx >/dev/null 2>&1; then
                    am start -n com.dergoogler.mmrl.wx/.ui.activity.webui.WebUIActivity -e MOD_ID enreztweak >/dev/null 2>&1 && exit 0
                fi
            fi
        fi
        # Prefer an external WebUI window. It needs no numeric terminal input
        # and works from the Magisk Action button.
        if [ -z "${ET_ACTION_TUI:-}" ]; then
            echo "Opening the EnreZ Tweaks WebUI..."
            if sh "$MODDIR/bin/et-webui.sh"; then
                exit 0
            fi
            echo "WebUI could not start; falling back to the terminal menu."
        fi
        exec sh "$MODDIR/bin/et-ui.sh"
        ;;
esac
