#!/usr/bin/env python3
"""Let AMOLED black and the accent colour reach the colours Spotify writes into its code.

Compose screens (the player among them) don't take their colours from the resource table: Spotify's code
holds them as constants, `const-wide vN, 0xff121212L` handed to Compose's Color(long), and a few as ints.
Each such constant whose colour com.taurus.mod.look.Palette declares a field for becomes a read of that
field:

    const-wide vN, 0xff121212L          ->  sget-wide vN, Lcom/taurus/mod/look/Palette;->w121212:J
    const vN, -0xededee  (0xff121212)   ->  sget vN, Lcom/taurus/mod/look/Palette;->i121212:I

Same register, same width, and a field reference only (Spotify's method tables are full). The fields start
at the original colours and Palette.install changes them at launch, before any screen is built. The list
of colours is read from Palette.java, so the two never disagree.

Usage: patch_palette.py <decompiled-apktool-dir> <Palette.java> [--apply]
"""
import re
import sys
from pathlib import Path

FIELD_RE = re.compile(r'public static (long|int) ([wi])([0-9a-f]{6}) =')
CLASS = "Lcom/taurus/mod/look/Palette;"


def main() -> None:
    args = sys.argv[1:]
    apply = "--apply" in args
    args = [a for a in args if a != "--apply"]
    if len(args) != 2:
        raise SystemExit(__doc__)
    root, java = Path(args[0]), Path(args[1])
    fields = FIELD_RE.findall(java.read_text())
    if not fields:
        raise SystemExit(f"no colour field in {java}")
    rules = []
    for kind, prefix, rgb in fields:
        argb = 0xFF000000 | int(rgb, 16)
        if kind == "long":
            pattern = re.compile(rf'^(\s*)const-wide (?P<reg>[vp]\d+), 0x{argb:x}L$', re.M)
            rules.append((pattern, f"sget-wide \\g<reg>, {CLASS}->w{rgb}:J"))
        else:
            signed = argb - (1 << 32)
            pattern = re.compile(rf'^(\s*)const (?P<reg>[vp]\d+), -0x{-signed:x}$', re.M)
            rules.append((pattern, f"sget \\g<reg>, {CLASS}->i{rgb}:I"))
    counts = {}
    files = 0
    for f in root.glob("smali*/**/*.smali"):
        if "/com/taurus/" in f.as_posix():
            continue
        text = f.read_text(errors="ignore")
        if "0xff" not in text and "-0x" not in text:
            continue
        new = text
        for pattern, repl in rules:
            new, n = pattern.subn(lambda m, r=repl: m.group(1) + m.expand(r), new)
            if n:
                counts[repl.split("->")[1]] = counts.get(repl.split("->")[1], 0) + n
        if new != text:
            files += 1
            if apply:
                f.write_text(new)
    total = sum(counts.values())
    if total == 0:
        raise SystemExit("no colour constant found")
    print(f"{'PATCHED' if apply else 'FOUND'} {total} colour constant(s) in {files} file(s): "
          + ", ".join(f"{k} {v}" for k, v in sorted(counts.items())))


if __name__ == "__main__":
    main()
