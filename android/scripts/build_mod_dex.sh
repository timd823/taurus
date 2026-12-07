#!/usr/bin/env bash
# Compiles android/App's Java sources (Mod, SettingsActivity) into a standalone classes.dex
# and merges it into an already-built APK as the next classesN.dex, relying on Android's native
# multidex (API 21+) to load it with no further wiring. Run this AFTER `apktool b`, never before —
# apktool only touches its own smali_classesN folders, so this step is always separate.
#
# Toolchain note: this container's d8 (Android build-tools r34, "R8_8.2.2-dev") crashes with an
# internal NullPointerException on anonymous inner classes compiled by a modern javac. Keep all
# classes under android/App as named (static nested, or top-level) classes — never anonymous —
# or this step breaks again. Same crash on anything that makes javac emit a synthetic bridge
# method (implementing Comparator<T> etc.), so sort by hand and avoid generic interface impls.
#
# Usage: build_mod_dex.sh <built-apk> [android-jar-path]
set -euo pipefail

APK="${1:?usage: build_mod_dex.sh <built-apk> [android-jar]}"
ANDROID_JAR="${2:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.tools/platform36/android-36" && pwd)/android.jar}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
APP_SRC="$ROOT/android/App"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Stubs of RxJava types that ship inside Spotify: compile-time only, never packaged.
mkdir -p "$WORK/stubs"
javac --release 8 -d "$WORK/stubs" $(find "$ROOT/android/stubs" -name '*.java')

# The commit this build is made from, for the update check (App/UpdateCheck.java). GITHUB_SHA in CI.
COMMIT="${GITHUB_SHA:-$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown)}"
VERSION="$(tr -d '[:space:]' < "$ROOT/android/version.txt" 2>/dev/null || echo 0.0.0)"
# Crash reports go to GitHub issues without a sign-in through a token of their own (CrashReport.java),
# given to CI as the TAURUS_CRASH_TOKEN secret. Kept XOR-ed so it is not a plain string in the APK; that
# hides it from casual scanning only, anyone can still take it out, so it must be a fine-grained token
# that can do nothing but open issues on this repository. Without it, reports open GitHub's issue form.
CRASH_KEY=93
CRASH_TOKEN_CODES="$(python3 - "${TAURUS_CRASH_TOKEN:-}" "$CRASH_KEY" <<'PY'
import sys
print(",".join(str(ord(c) ^ int(sys.argv[2])) for c in sys.argv[1]))
PY
)"
mkdir -p "$WORK/gen/com/taurus/mod"
cat > "$WORK/gen/com/taurus/mod/BuildInfo.java" <<JAVA
package com.taurus.mod;

/** Written by build_mod_dex.sh. */
public final class BuildInfo {
    public static final String COMMIT = "$COMMIT";
    public static final long BUILT = $(date +%s)L;
    public static final String VERSION = "$VERSION";
    static final int CRASH_KEY = $CRASH_KEY;
    static final int[] CRASH_TOKEN = {$CRASH_TOKEN_CODES};

    private BuildInfo() {}
}
JAVA

javac -encoding UTF-8 -g --release 8 -d "$WORK/classes" -cp "$ANDROID_JAR:$WORK/stubs" \
  "$APP_SRC"/com/taurus/mod/*.java "$WORK/gen/com/taurus/mod/BuildInfo.java" \
  $(find "$ROOT/android/Shared" "$ROOT/android/Native" "$ROOT/android/Redesigned" -name "*.java")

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
