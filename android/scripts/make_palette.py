#!/usr/bin/env python3
"""Write the resource project for AMOLED black and the accent colour (com.taurus.mod.look.Palette).

Spotify's views take their colours from its resource table. Android 11 and later let an app lay a second
table over its own at runtime (ResourcesLoader), and a value there wins over the APK's when its
configuration is the same. This collects every colour Palette may change, in every values-* folder where it
is a plain #AARRGGBB, and writes them with their ORIGINAL values to <out>/res, together with
<out>/ids.txt (aapt2 --stable-ids: Spotify's own ids, from public.xml) and a manifest naming Spotify's
package. build_apk.sh links that into a table and ships it as assets/taurus_palette.arsc; at launch
Palette rewrites the colour values in a copy (grey to black, green to the accent) and loads it.

Which colours: neutral greys from #030303 to #191919 (as the iOS AMOLED switch, which takes greys darker
than #1A1A1A), and Spotify's greens #1ED760 and #1DB954 (the iOS accent switch's two), any alpha.

Usage: make_palette.py <decompiled-apktool-dir> <out-dir>
"""
import re
import sys
from pathlib import Path

PACKAGE = "com.spotify.music"
GREENS = (0x1ED760, 0x1DB954)
COLOR_RE = re.compile(r'<color name="([^"]+)">#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})</color>')
PUBLIC_RE = re.compile(r'<public type="color" name="([^"]+)" id="(0x[0-9a-f]+)"')


def changes(argb: int) -> bool:
    r, g, b = (argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF
    grey = 3 <= r <= 0x19 and abs(r - g) <= 5 and abs(g - b) <= 5 and abs(r - b) <= 5
    return grey or (argb & 0xFFFFFF) in GREENS


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    dec, out = Path(sys.argv[1]), Path(sys.argv[2])
    ids = dict(PUBLIC_RE.findall((dec / "res/values/public.xml").read_text()))
    used = set()
    total = 0
    for colors in sorted(dec.glob("res/values*/colors.xml")):
        entries = []
        for name, value in COLOR_RE.findall(colors.read_text()):
            argb = int(value, 16) | (0xFF000000 if len(value) == 6 else 0)
            if name in ids and changes(argb):
                entries.append(f'    <color name="{name}">#{argb:08x}</color>\n')
                used.add(name)
        if not entries:
            continue
        target = out / "res" / colors.parent.name / "colors.xml"
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n' + "".join(entries) + "</resources>\n")
        total += len(entries)
    if not used:
        raise SystemExit("no colour to change found")
    (out / "ids.txt").write_text("".join(f"{PACKAGE}:color/{n} = {ids[n]}\n" for n in sorted(used)))
    (out / "AndroidManifest.xml").write_text(
        f'<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="{PACKAGE}"/>\n')
    print(f"palette: {len(used)} colour(s), {total} value(s)")


if __name__ == "__main__":
    main()
