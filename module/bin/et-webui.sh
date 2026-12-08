#!/system/bin/sh
# Serve the WebUI on 127.0.0.1 with a one-time token, then open a browser.
# shellcheck shell=sh
MODDIR=$(CDPATH='' cd -- "$(dirname -- "$0")/.." 2>/dev/null && pwd)
PATH="/system/bin:/system/xbin:${PATH:-}"
export PATH
DATA="${ET_ROOT:-}/data/adb/enreztweak"
mkdir -p "$DATA" 2>/dev/null || true

BUSYBOX=""
for _b in "${MAGISKTMP:-}/busybox" /data/adb/magisk/busybox /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox /data/adb/apd/bin/busybox "$(command -v busybox 2>/dev/null)"; do
    [ -n "$_b" ] && [ -x "$_b" ] && { BUSYBOX=$_b; break; }
done
if [ -z "$BUSYBOX" ]; then
    echo "No busybox httpd found. Use the terminal menu instead:"
    echo "  sh $MODDIR/bin/et-ui.sh"
    exit 1
fi

_r=$(od -An -N2 -tu2 /dev/urandom 2>/dev/null | tr -d ' ')
case "$_r" in ''|*[!0-9]*) _r=$(date +%S) ;; esac
PORT=$((18000 + _r % 1000))
TOKEN=$(od -An -N16 -tx1 /dev/urandom 2>/dev/null | tr -d ' \n')
[ -n "$TOKEN" ] || TOKEN="et$(date +%s)"
printf '%s' "$TOKEN" >"$DATA/webui.token"
chmod 600 "$DATA/webui.token" 2>/dev/null || true

rm -rf "$DATA"/webui-* 2>/dev/null || true
TMPWEB="$DATA/webui-$$"
rm -rf "$TMPWEB" 2>/dev/null || true
mkdir -p "$TMPWEB" 2>/dev/null || true
cp -r "$MODDIR/webroot"/. "$TMPWEB"/ 2>/dev/null || true
chmod 0755 "$TMPWEB/cgi-bin/api" 2>/dev/null || true
printf '%s\n' "$MODDIR" >"$TMPWEB/.moddir" 2>/dev/null || true

MODDIR="$MODDIR" "$BUSYBOX" httpd -f -p "127.0.0.1:${PORT}" -h "$TMPWEB" &
PID=$!
( sleep 900; kill "$PID" 2>/dev/null ) &
WATCH=$!

cleanup() {
    kill "$PID" 2>/dev/null || true
    kill "$WATCH" 2>/dev/null || true
    rm -rf "$TMPWEB" 2>/dev/null || true
    rm -f "$DATA/webui.token" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

URL="http://127.0.0.1:${PORT}/?token=${TOKEN}"
echo "EnreZ Tweaks WebUI: $URL"
echo "Local-only, token-protected. Closing this session stops the server."
if ! am start -a android.intent.action.VIEW -d "$URL" >/dev/null 2>&1; then
    echo "Could not open a browser. Use the URL above or set ET_ACTION_TUI=1."
    cleanup
    exit 1
fi

wait "$PID" 2>/dev/null
cleanup
