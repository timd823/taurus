#!/usr/bin/env python3
"""Find the smali file and line to hook Spotify's real Application.onCreate.

Spotify's Android app is R8-obfuscated: internal class and method names change on every
release. The one name that survives is the Application class AndroidManifest.xml points
at (android:name on <application>) — the manifest merger has to find it by that name, so
R8 keeps it. Everything that class extends is fair game for renaming next version.

This walks the .super chain from that manifest-named class until it finds the real
onCreate()V override (the one that calls invoke-super ...->onCreate()V on its own
superclass), and prints the file and the line right after that call — the stable spot to
insert a hook, independent of what anything in the chain happens to be named this version.

Usage: find_application_hook.py <decompiled-apktool-dir>
"""
import re
import sys
from pathlib import Path


def smali_path(root: Path, dotted_class: str) -> Path | None:
    rel = dotted_class.replace(".", "/") + ".smali"
    for candidate in root.glob(f"smali_classes*/{rel}"):
        return candidate
    direct = root / "smali" / rel
    return direct if direct.is_file() else None


def application_class(root: Path) -> str:
    manifest = (root / "AndroidManifest.xml").read_text()
    match = re.search(r'<application\b[^>]*\sandroid:name="([^"]+)"', manifest)
    if not match:
        raise SystemExit("no android:name on <application> in AndroidManifest.xml")
    name = match.group(1)
    return name[1:] if name.startswith(".") else name


def super_class(smali_text: str) -> str | None:
    match = re.search(r'^\.super L([^;]+);', smali_text, re.MULTILINE)
    if not match:
        return None
    return match.group(1).replace("/", ".")


def find_oncreate_hook(smali_text: str) -> str | None:
    for method_match in re.finditer(
        r'\.method\b[^\n]*\bonCreate\(\)V\n(.*?)\n\.end method', smali_text, re.DOTALL
    ):
        body = method_match.group(1)
        for line_match in re.finditer(
            r'^([ \t]*invoke-super\s*\{[^}]*\},\s*L[^;]+;->onCreate\(\)V)\s*$',
            body, re.MULTILINE
        ):
            return line_match.group(1)
    return None


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    root = Path(sys.argv[1])
    dotted = application_class(root)
    print(f"manifest application class: {dotted}")

    seen = set()
    while dotted and dotted not in seen:
        seen.add(dotted)
        path = smali_path(root, dotted)
        if path is None:
            print(f"  {dotted}: no smali file found (platform class, stop here)")
            return
        text = path.read_text()
        hook_line = find_oncreate_hook(text)
        if hook_line:
            line_no = text[: text.index(hook_line)].count("\n") + 1
            print(f"HOOK HERE: {path}:{line_no}")
            print(f"  insert your invoke-static call right after:\n    {hook_line.strip()}")
            return
        print(f"  {dotted}: no onCreate override here, checking its superclass")
        dotted = super_class(text)

    print("no onCreate override found walking the superclass chain")


if __name__ == "__main__":
    main()
