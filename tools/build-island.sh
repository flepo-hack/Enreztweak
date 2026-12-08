#!/usr/bin/env sh
# Build the EnreZ Island APK from island/ source.
# Requires JDK 17+ and Android SDK platform 34 + build-tools 34.0.0.
set -eu

ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
ISLAND="$ROOT/island"
OUT="$ROOT/module/assets/apk/EnreZIsland.apk"
BUILD="$ISLAND/build"

if [ -z "${JAVA_HOME:-}" ]; then
    for _j in /workspace/tools/jdk-* "$HOME/.jdks"/*; do
        [ -x "$_j/bin/javac" ] && { JAVA_HOME=$_j; break; }
    done
fi
[ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/javac" ] || {
    echo "error: JDK 17+ not found. Set JAVA_HOME." >&2
    exit 1
}

if [ -z "${ANDROID_HOME:-}" ]; then
    for _a in /workspace/android-sdk "$HOME/Android/Sdk" /opt/android-sdk; do
        [ -d "$_a/platforms" ] && { ANDROID_HOME=$_a; break; }
    done
fi
[ -n "${ANDROID_HOME:-}" ] && [ -d "$ANDROID_HOME/platforms/android-34" ] || {
    echo "error: Android SDK platform 34 not found. Set ANDROID_HOME." >&2
    exit 1
}

BT="$ANDROID_HOME/build-tools/34.0.0"
[ -x "$BT/aapt2" ] || BT=$(find "$ANDROID_HOME/build-tools" -maxdepth 1 -mindepth 1 -type d | sort -V | tail -n 1)
[ -x "$BT/aapt2" ] || { echo "error: aapt2 not found" >&2; exit 1; }

export JAVA_HOME
export PATH="$JAVA_HOME/bin:$BT:$PATH"

rm -rf "$BUILD"
mkdir -p "$BUILD/gen" "$BUILD/classes" "$BUILD/dex" "$(dirname "$OUT")"

echo "== compile resources =="
"$BT/aapt2" compile --dir "$ISLAND/res" -o "$BUILD/res.zip"

echo "== link resources =="
"$BT/aapt2" link \
    -o "$BUILD/base.apk" \
    -I "$ANDROID_HOME/platforms/android-34/android.jar" \
    --manifest "$ISLAND/AndroidManifest.xml" \
    -R "$BUILD/res.zip" \
    --java "$BUILD/gen" \
    --auto-add-overlay \
    --min-sdk-version 26 \
    --target-sdk-version 34 \
    --version-code 2 \
    --version-name 1.1

echo "== compile java =="
find "$ISLAND/src" "$BUILD/gen" -name '*.java' | sort >"$BUILD/sources.txt"
"$JAVA_HOME/bin/javac" \
    -source 8 -target 8 -Xlint:-options \
    -classpath "$ANDROID_HOME/platforms/android-34/android.jar" \
    -d "$BUILD/classes" @"$BUILD/sources.txt"

echo "== dex =="
find "$BUILD/classes" -name '*.class' | sort >"$BUILD/classes.txt"
"$BT/d8" --min-api 26 --lib "$ANDROID_HOME/platforms/android-34/android.jar" \
    --output "$BUILD/dex" @"$BUILD/classes.txt"

echo "== package =="
cp "$BUILD/base.apk" "$BUILD/unsigned.apk"
if command -v zip >/dev/null 2>&1; then
    (cd "$BUILD/dex" && zip -q -uj ../unsigned.apk classes.dex)
else
    python3 - "$BUILD/unsigned.apk" "$BUILD/dex/classes.dex" <<'PY'
import sys
import zipfile

apk, dex = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(apk, "a", zipfile.ZIP_DEFLATED) as z:
    z.write(dex, "classes.dex")
PY
fi
"$BT/zipalign" -f 4 "$BUILD/unsigned.apk" "$BUILD/aligned.apk"

if [ ! -f "$ISLAND/debug.keystore" ]; then
    "$JAVA_HOME/bin/keytool" -genkeypair \
        -keystore "$ISLAND/debug.keystore" \
        -storepass android -alias androiddebugkey -keypass android \
        -dname "CN=Android Debug,O=Android,C=US" \
        -keyalg RSA -keysize 2048 -validity 10000 >/dev/null 2>&1
fi

"$BT/apksigner" sign \
    --ks "$ISLAND/debug.keystore" \
    --ks-pass pass:android --key-pass pass:android \
    --ks-key-alias androiddebugkey \
    --out "$OUT" "$BUILD/aligned.apk"
rm -f "$OUT.idsig"

"$BT/apksigner" verify --print-certs "$OUT" | head -n 3
echo "built: $OUT ($(wc -c <"$OUT") bytes)"
