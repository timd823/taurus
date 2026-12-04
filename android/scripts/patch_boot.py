#!/usr/bin/env python3
"""Insert the mod's init call into Spotify's real Application.onCreate (found structurally by
find_application_hook.py, so it follows the obfuscated names across versions).

If the invoke-super sits inside a try block, the call goes after that block's .catch line so it runs
outside the try range.

Usage: patch_boot.py <decompiled-apktool-dir> [--apply]
"""
import re
import subprocess
import sys
from pathlib import Path

CALL = "    invoke-static {p0}, Lcom/taurus/mod/Mod;->init(Landroid/content/Context;)V\n"


def main() -> None:
    args = sys.argv[1:]
    apply = "--apply" in args
    args = [a for a in args if a != "--apply"]
    if len(args) != 1:
        raise SystemExit(__doc__)
    here = Path(__file__).resolve().parent
    out = subprocess.run([sys.executable, str(here / "find_application_hook.py"), args[0]],
                         capture_output=True, text=True, check=True).stdout
    m = re.search(r'HOOK HERE: (.+?):(\d+)', out)
    if not m:
        raise SystemExit("hook point not found:\n" + out)
    path, line_no = Path(m.group(1)), int(m.group(2))
    lines = path.read_text().split("\n")
    idx = line_no - 1
    assert "invoke-super" in lines[idx] and "->onCreate()V" in lines[idx], lines[idx]
    if "Lcom/taurus/mod/Mod;->init" in "\n".join(lines):
        print(f"already patched: {path}")
        return
    insert_at = idx + 1
    j = idx + 1
    while j < len(lines) and not lines[j].strip():
        j += 1
    if j < len(lines) and lines[j].strip().startswith(":try_end_"):
        k = j + 1
        while k < len(lines) and not lines[k].strip().startswith(".catch"):
            k += 1
        insert_at = k + 1
    print(f"{'PATCHED' if apply else 'FOUND'} {path}: Mod.init after line {insert_at}")
    if apply:
        lines[insert_at:insert_at] = ["", CALL.rstrip("\n")]
        path.write_text("\n".join(lines))


if __name__ == "__main__":
    main()
