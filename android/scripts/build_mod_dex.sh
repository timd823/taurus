#!/usr/bin/env bash
# Compiles android/App's Java sources (Mod, SettingsActivity) into a standalone classes.dex
# and merges it into an already-built APK as the next classesN.dex, relying on Android's native
# multidex (API 21+) to load it with no further wiring. Run this AFTER `apktool b`, never before —
# apktool only touches its own smali_classesN folders, so this step is always separate.
#
# Toolchain note: this container's d8 (Android build-tools r34, "R8_8.2.2-dev") crashes with an
# internal NullPointerException on anonymous inner classes compiled by a modern javac. Keep all
# classes under android/App as named (static nested, or top-level) classes — never anonymous —
# or this step breaks again.
#
# Usage: build_mod_dex.sh <built-apk> [android-jar-path]
set -euo pipefail

APK="${1:?usage: build_mod_dex.sh <built-apk> [android-jar]}"
ANDROID_JAR="${2:-$HOME/.android-platform/android-36/android.jar}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
APP_SRC="$ROOT/android/App"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

javac -g -d "$WORK/classes" -cp "$ANDROID_JAR" -bootclasspath "$ANDROID_JAR" \
  "$APP_SRC"/com/taurus/mod/*.java

D8="$ROOT/android/.tools/build-tools/d8"
if [ ! -x "$D8" ]; then
  D8="$(find "$ROOT/android/.tools" -maxdepth 3 -iname d8 -type f | head -1)"
fi
"$D8" --min-api 24 --output "$WORK" $(find "$WORK/classes" -name '*.class')

# Next free classesN.dex index: classes.dex (unsuffixed) counts as N=1.
NEXT=$(unzip -l "$APK" | grep -oE 'classes[0-9]*\.dex' | sed -E 's/classes([0-9]*)\.dex/\1/; s/^$/1/' | sort -n | tail -1)
NEXT=$((NEXT + 1))

cp "$WORK/classes.dex" "$WORK/classes${NEXT}.dex"
( cd "$WORK" && zip -j "$APK" "classes${NEXT}.dex" )
echo "Merged android/App classes into ${APK} as classes${NEXT}.dex"
