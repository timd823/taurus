#!/usr/bin/env python3
"""Free method-table slots in a full dex by moving a few big, uninvolved classes to a roomy one.

R8 packs each of Spotify's dex files to the 65536-method limit (classes7.dex holds exactly 65536).
A patch that needs even one new method reference there cannot be assembled. Moving whole classes
out of that smali folder into a nearly empty one (smali_classes13) removes every method reference
only they used; Android loads classes by name across all dex files, so behaviour is unchanged.

Usage: make_room.py <decompiled-dir> <from-folder> <to-folder> [count] [--apply]
"""
import sys
from pathlib import Path


def main() -> None:
    args = [a for a in sys.argv[1:] if a != "--apply"]
    apply = "--apply" in sys.argv
    if len(args) < 3:
        raise SystemExit(__doc__)
    root = Path(args[0])
    src, dst = root / args[1], root / args[2]
    count = int(args[3]) if len(args) > 3 else 3

    # Biggest plain classes first (most unique method references), skipping anything the mod touches,
    # enums/interfaces, and Android components that live by name in the manifest.
    candidates = []
    for f in src.rglob("*.smali"):
        text = f.read_text()
        head = text[:400]
        if "com/taurus/mod" in text or ".super Landroid/app/" in head or ".super Landroid/content/" in head:
            continue
        if "interface" in head.split("\n")[0] or " enum " in head.split("\n")[0] or "$" in f.name:
            continue
        candidates.append((f.stat().st_size, f))
    candidates.sort(key=lambda t: -t[0])

    for size, f in candidates[:count]:
        target = dst / f.relative_to(src)
        print(f"{'MOVED' if apply else 'WOULD MOVE'} {f.relative_to(root)} ({size} bytes) -> {target.relative_to(root)}")
        if apply:
            target.parent.mkdir(parents=True, exist_ok=True)
            f.rename(target)


if __name__ == "__main__":
    main()
