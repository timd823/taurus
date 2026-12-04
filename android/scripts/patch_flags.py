#!/usr/bin/env python3
"""Hook Spotify's remote-config property parsers so flags can be overridden and listed.

Spotify Android reads every remote-config boolean ("android-libs-marquee:enable_marquee", ...) through
one small interface, obfuscated but shaped
    a(String, Enum) Enum;  b(int, int, int, String) int;  c(String, boolean) boolean
with one implementation per configuration snapshot. Each implementation's boolean method gets, first:

    sput-object p0, Lcom/taurus/mod/flags/Flags;->parser:Ljava/lang/Object;
    sget-object v0, Lcom/taurus/mod/flags/Flags;->gate:Ljava/util/Map;
    if-eqz v0, :pass
    v1 = p2 ? Boolean.TRUE : Boolean.FALSE
    v0 = gate.put(key, v1)          # records the key and its in-code default, answers an override or null
    if-eqz v0, :pass
    return ((Boolean) v0).booleanValue()

The parsers sit in dex files whose method tables are full, so the hook reuses Map.put and
Boolean.booleanValue (both already referenced there) and otherwise only adds field references.
com.taurus.mod.flags.Flags decides; the parser kept in Flags.parser lets the flags page read a
flag's live value. .locals goes up to 2; these methods take three parameter registers, so every
register stays addressable by the 4-bit instruction forms.

Usage: patch_flags.py <decompiled-apktool-dir> [--apply]
"""
import re
import sys
from pathlib import Path

SIGNATURES = (
    "(Ljava/lang/String;Ljava/lang/Enum;)Ljava/lang/Enum;",
    "(IIILjava/lang/String;)I",
    "(Ljava/lang/String;Z)Z",
)
MAP_PUT = "Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;"
BOOLEAN_VALUE = "Ljava/lang/Boolean;->booleanValue()Z"
HOOK = (
    "\n\n    sput-object p0, Lcom/taurus/mod/flags/Flags;->parser:Ljava/lang/Object;\n\n"
    "    sget-object v0, Lcom/taurus/mod/flags/Flags;->gate:Ljava/util/Map;\n\n"
    "    if-eqz v0, :taurus_flag_pass\n\n"
    "    sget-object v1, Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;\n\n"
    "    if-eqz p2, :taurus_flag_default\n\n"
    "    sget-object v1, Ljava/lang/Boolean;->TRUE:Ljava/lang/Boolean;\n\n"
    "    :taurus_flag_default\n"
    f"    invoke-interface {{v0, p1, v1}}, {MAP_PUT}\n\n"
    "    move-result-object v0\n\n"
    "    if-eqz v0, :taurus_flag_pass\n\n"
    "    check-cast v0, Ljava/lang/Boolean;\n\n"
    f"    invoke-virtual {{v0}}, {BOOLEAN_VALUE}\n\n"
    "    move-result v0\n\n"
    "    return v0\n\n"
    "    :taurus_flag_pass\n"
)
LOCALS_RE = re.compile(r'^(\s*\.locals )(\d+)\s*$', re.M)


def class_name(text: str) -> str:
    return re.search(r'^\.class[^\n]* (L[^;\s]+;)', text, re.M).group(1)


def main() -> None:
    args = sys.argv[1:]
    apply = "--apply" in args
    args = [a for a in args if a != "--apply"]
    if len(args) != 1:
        raise SystemExit(__doc__)
    root = Path(args[0])

    files = {}
    interfaces = []
    for f in root.rglob("*.smali"):
        text = f.read_text(errors="ignore")
        files[f] = text
        if not text.startswith(".class public interface abstract"):
            continue
        methods = re.findall(r'^\.method public abstract \w+(\([^)]*\)\S+)$', text, re.M)
        if sorted(methods) == sorted(SIGNATURES):
            interfaces.append(class_name(text))
    if len(interfaces) != 1:
        raise SystemExit(f"expected one property parser interface, found {interfaces}")
    iface = interfaces[0]
    print(f"Property parser interface: {iface}")

    patched = 0
    for f, text in files.items():
        if f".implements {iface}\n" not in text:
            continue
        header = re.search(r'^\.method public (?:final )?(\w+)\(Ljava/lang/String;Z\)Z$', text, re.M)
        if not header:
            raise SystemExit(f"{f}: no boolean method")
        if "Flags;->gate" in text:
            print(f"{f}: already patched")
            continue
        dex_dir = f.parts[len(root.parts)]
        dex_text = (t for p, t in files.items() if p.parts[len(root.parts)] == dex_dir)
        have_put = have_bool = False
        for t in dex_text:
            have_put = have_put or MAP_PUT in t
            have_bool = have_bool or BOOLEAN_VALUE in t
            if have_put and have_bool:
                break
        if not (have_put and have_bool):
            raise SystemExit(f"{dex_dir} lacks Map.put or Boolean.booleanValue to reuse")
        locals_match = LOCALS_RE.search(text, header.end())
        count = max(int(locals_match.group(2)), 2)
        print(f"{'PATCHED' if apply else 'FOUND'} {class_name(text)}.{header.group(1)}(String, boolean) ({f})")
        if apply:
            text = text[: locals_match.start()] + f"{locals_match.group(1)}{count}" + HOOK + text[locals_match.end():]
            f.write_text(text)
        patched += 1
    if patched == 0:
        raise SystemExit("no property parser implementation found")


if __name__ == "__main__":
    main()
