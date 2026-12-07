#!/usr/bin/env python3
"""Free method-table slots in full dex files by moving big, uninvolved classes to the roomiest one.

R8 packs each of Spotify's dex files to the 65536-method limit. A patch that needs even one new method
reference in such a dex cannot be assembled (apktool: "Unsigned short value out of range: 65536").
Moving whole classes out of that smali folder into the one with the most room removes every method
reference only they used; Android loads classes by name across all dex files, so behaviour is unchanged.

Which folders are full changes with every Spotify version (the lyrics hook sat in smali_classes7 on
9.2.2, in smali_classes9 on 9.2.8), so the default mode counts them:

    make_room.py <decompiled-dir> --auto [--apply]
        every smali folder whose method references (definitions plus calls, as the dex writer counts
        them) are over the limit gives up its biggest uninvolved classes until it fits

    make_room.py <decompiled-dir> <from-folder> <to-folder> [count] [--apply]
        the old fixed form: move `count` classes from one folder to another
"""
import re
import sys
from pathlib import Path

LIMIT = 65536
# Room left in a folder after a move, for references a later step (or apktool itself) may add.
MARGIN = 64
METHOD_REF = re.compile(r'(L[^;\s]+;)->([^\s(:]+)(\([^\s)]*\)\S+)')
CLASS_LINE = re.compile(r'^\.class[^\n]* (L[^;\s]+;)', re.M)
METHOD_DEF = re.compile(r'^\.method[^\n]* ([^\s(]+)(\([^\s)]*\)\S+)\s*$', re.M)


def refs_of(path: Path) -> set:
    text = path.read_text(errors="replace")
    found = set(m.group(0) for m in METHOD_REF.finditer(text))
    cls = CLASS_LINE.search(text)
    if cls:
        for m in METHOD_DEF.finditer(text):
            found.add(f"{cls.group(1)}->{m.group(1)}{m.group(2)}")
    return found


def folder_refs(folder: Path) -> dict:
    return {f: refs_of(f) for f in folder.rglob("*.smali")}


def movable(f: Path) -> bool:
    text = f.read_text(errors="replace")
    head = text[:400]
    first = head.split("\n")[0]
    if "com/taurus/mod" in text or ".super Landroid/app/" in head or ".super Landroid/content/" in head:
        return False
    if "interface" in first or " enum " in first or "$" in f.name:
        return False
    return True


def auto(root: Path, apply: bool) -> None:
    folders = sorted(p for p in root.iterdir() if p.is_dir() and p.name.startswith("smali"))
    per_file = {d: folder_refs(d) for d in folders}
    totals = {d: len(set().union(*per_file[d].values())) if per_file[d] else 0 for d in folders}
    for d in folders:
        print(f"{d.name}: {totals[d]} method references")
    for d in folders:
        if totals[d] < LIMIT - MARGIN:
            continue
        files = per_file[d]
        candidates = sorted((f for f in files if movable(f)), key=lambda f: -len(files[f]))
        moved = 0
        while totals[d] >= LIMIT - MARGIN and candidates:
            f = candidates.pop(0)
            # The roomiest other folder, by its count as it stands now.
            dst = min((x for x in folders if x != d), key=lambda x: totals[x])
            target = dst / f.relative_to(d)
            if target.exists():
                continue
            refs = files.pop(f)
            if apply:
                target.parent.mkdir(parents=True, exist_ok=True)
                f.rename(target)
            per_file[dst][target] = refs
            totals[d] = len(set().union(*files.values())) if files else 0
            totals[dst] = len(set().union(*per_file[dst].values()))
            moved += 1
            print(f"{'MOVED' if apply else 'WOULD MOVE'} {f.relative_to(root)} -> {target.relative_to(root)}: "
                  f"{d.name} now {totals[d]}, {dst.name} now {totals[dst]}")
        if totals[d] >= LIMIT - MARGIN:
            raise SystemExit(f"{d.name} is still full ({totals[d]}) after moving {moved} classes")


def fixed(root: Path, src_name: str, dst_name: str, count: int, apply: bool) -> None:
    src, dst = root / src_name, root / dst_name
    candidates = sorted(((f.stat().st_size, f) for f in src.rglob("*.smali") if movable(f)), key=lambda t: -t[0])
    for size, f in candidates[:count]:
        target = dst / f.relative_to(src)
        print(f"{'MOVED' if apply else 'WOULD MOVE'} {f.relative_to(root)} ({size} bytes) -> {target.relative_to(root)}")
        if apply:
            target.parent.mkdir(parents=True, exist_ok=True)
            f.rename(target)


def main() -> None:
    apply = "--apply" in sys.argv
    args = [a for a in sys.argv[1:] if a not in ("--apply", "--auto")]
    if not args:
        raise SystemExit(__doc__)
    root = Path(args[0])
    if "--auto" in sys.argv:
        auto(root, apply)
    elif len(args) >= 3:
        fixed(root, args[1], args[2], int(args[3]) if len(args) > 3 else 3, apply)
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
