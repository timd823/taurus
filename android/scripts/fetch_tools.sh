#!/usr/bin/env bash
# Downloads the Android build tooling into android/.tools (gitignored). Idempotent.
# Layout matches what build_apk.sh / build_mod_dex.sh expect:
#   .tools/apktool.jar, .tools/android-14/{zipalign,apksigner,d8} (build-tools r34),
#   .tools/platform36/android-36/android.jar
set -euo pipefail
TOOLS="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.tools"
mkdir -p "$TOOLS"
cd "$TOOLS"

[ -f apktool.jar ] || curl -fsSL -o apktool.jar \
  https://github.com/iBotPeaches/Apktool/releases/download/v2.9.3/apktool_2.9.3.jar

if [ ! -x android-14/zipalign ]; then
  curl -fsSL -o build-tools.zip https://dl.google.com/android/repository/build-tools_r34-linux.zip
  unzip -q -o build-tools.zip && rm build-tools.zip
fi

if [ ! -f platform36/android-36/android.jar ]; then
  mkdir -p platform36
  curl -fsSL -o platform36.zip https://dl.google.com/android/repository/platform-36_r02.zip
  unzip -q -o platform36.zip -d platform36 && rm platform36.zip
fi
echo "tools ready in $TOOLS"
