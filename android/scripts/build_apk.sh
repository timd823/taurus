#!/usr/bin/env bash
# Full pipeline: a stock Spotify Android APK in, a signed Taurus-patched APK out.
#
#   decompile -> boot hook -> ad block -> privacy -> lyrics -> audio effects -> manifest
#   -> rebuild -> add the mod's compiled classes as an extra dex -> zipalign -> sign -> verify
#
# Usage: build_apk.sh <stock-spotify.apk> <output.apk>
# Needs android/.tools (run fetch_tools.sh first), java 17+, python3, javac.
set -euo pipefail

IN="$(realpath "${1:?usage: build_apk.sh <stock.apk> <out.apk>}")"
OUT="$(realpath -m "${2:?usage: build_apk.sh <stock.apk> <out.apk>}")"
SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS="$SCRIPTS/../.tools"
BT="$TOOLS/android-14"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$(dirname "$OUT")"

apktool() { java -Xmx4g -jar "$TOOLS/apktool.jar" "$@"; }

echo "== decompile"
apktool d -o "$WORK/dec" "$IN" >/dev/null

echo "== patches"
python3 "$SCRIPTS/patch_boot.py"     "$WORK/dec" --apply
python3 "$SCRIPTS/patch_ad_calls.py" "$WORK/dec" --apply | tail -1
python3 "$SCRIPTS/patch_privacy.py"  "$WORK/dec" --apply
python3 "$SCRIPTS/patch_upsell.py"   "$WORK/dec" --apply
python3 "$SCRIPTS/patch_flags.py"    "$WORK/dec" --apply
python3 "$SCRIPTS/patch_lyrics.py"   "$WORK/dec" --apply
python3 "$SCRIPTS/patch_audio.py"    "$WORK/dec" --apply
python3 "$SCRIPTS/patch_player.py"   "$WORK/dec" --apply
python3 "$SCRIPTS/patch_track_edits.py" "$WORK/dec" --apply
python3 "$SCRIPTS/patch_commands.py" "$WORK/dec" --apply | tail -1
python3 "$SCRIPTS/patch_palette.py"  "$WORK/dec" "$SCRIPTS/../Shared/com/taurus/mod/look/Palette.java" --apply
# AMOLED black and the accent colour: Spotify's colours concerned, as a resource table of their own that
# com.taurus.mod.look.Palette rewrites and lays over Spotify's at launch.
python3 "$SCRIPTS/make_palette.py" "$WORK/dec" "$WORK/palette"
"$BT/aapt2" compile --dir "$WORK/palette/res" -o "$WORK/palette/res.zip"
"$BT/aapt2" link -I "$TOOLS/platform36/android-36/android.jar" --manifest "$WORK/palette/AndroidManifest.xml" \
  --stable-ids "$WORK/palette/ids.txt" -o "$WORK/palette/palette.apk" "$WORK/palette/res.zip"
mkdir -p "$WORK/dec/assets"
unzip -p "$WORK/palette/palette.apk" resources.arsc > "$WORK/dec/assets/taurus_palette.arsc"
python3 "$SCRIPTS/patch_manifest.py" "$WORK/dec" --apply | tail -1
# R8 fills Spotify's dex files to the 65536-method limit; the patches add references to some of them.
# make_room counts every folder and moves big uninvolved classes out of the full ones.
python3 "$SCRIPTS/make_room.py" "$WORK/dec" --auto --apply

echo "== rebuild"
apktool b "$WORK/dec" -o "$WORK/built.apk" >/dev/null

echo "== mod classes"
"$SCRIPTS/build_mod_dex.sh" "$WORK/built.apk"

echo "== align + sign"
# TAURUS_KEYSTORE: the project's own key (the workflow's "Signing key" step), the same for every build so
# a new APK installs over the last one. Without it a key made here, which a later build won't share.
KS="${TAURUS_KEYSTORE:-$TOOLS/debug.keystore}"
if [ ! -f "$KS" ]; then
  keytool -genkeypair -keystore "$KS" -alias taurus -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass taurus123 -keypass taurus123 -dname "CN=Taurus,O=Taurus,C=US" >/dev/null 2>&1
fi
"$BT/zipalign" -f -p 4 "$WORK/built.apk" "$WORK/aligned.apk"
"$BT/apksigner" sign --ks "$KS" --ks-pass pass:taurus123 --key-pass pass:taurus123 \
  --ks-key-alias taurus --out "$OUT" "$WORK/aligned.apk"
"$BT/apksigner" verify "$OUT" && echo "== done: $OUT"
