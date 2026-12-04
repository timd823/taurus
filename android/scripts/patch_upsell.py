#!/usr/bin/env python3
"""Hook Retrofit's proxy InvocationHandler so Hide upsells can answer upsell calls empty.

Spotify's Premium prompts (the client messaging platform, "Pendragon"), its should-upsell checks and its
upsell offers are Retrofit interface calls. Retrofit is obfuscated, but its shape isn't: the class that
throws "API declarations must be interfaces." is Retrofit itself, and the InvocationHandler holding a
reference to it is the proxy every interface call goes through. Its
invoke(Object, Method, Object[]) gets, first thing:

    sget-object v0, Lcom/taurus/mod/adblock/RetrofitGate;->gate:Ljava/util/Map;
    if-eqz v0, :skip
    invoke-interface {v0, p2}, Ljava/util/Map;->get(Ljava/lang/Object;)Ljava/lang/Object;
    move-result-object v0
    if-eqz v0, :skip
    return-object v0

Retrofit sits in classes2, whose method table is full: the patch adds a field reference and reuses the
Map.get method reference the dex already has. What the gate answers is decided in
com.taurus.mod.adblock.RetrofitGate.

Usage: patch_upsell.py <decompiled-apktool-dir> [--apply]
"""
import re
import sys
from pathlib import Path

RETROFIT_MARKER = '"API declarations must be interfaces."'
INVOKE_HEADER = ".method public final invoke(Ljava/lang/Object;Ljava/lang/reflect/Method;[Ljava/lang/Object;)Ljava/lang/Object;"
MAP_GET = "Ljava/util/Map;->get(Ljava/lang/Object;)Ljava/lang/Object;"
GATE = (
    "\n\n    sget-object v0, Lcom/taurus/mod/adblock/RetrofitGate;->gate:Ljava/util/Map;\n\n"
    "    if-eqz v0, :taurus_upsell_pass\n\n"
    f"    invoke-interface {{v0, p2}}, {MAP_GET}\n\n"
    "    move-result-object v0\n\n"
    "    if-eqz v0, :taurus_upsell_pass\n\n"
    "    return-object v0\n\n"
    "    :taurus_upsell_pass\n"
)


def class_name(text: str) -> str:
    return re.search(r'^\.class[^\n]* (L[^;\s]+;)', text, re.M).group(1)


def main() -> None:
    args = sys.argv[1:]
    apply = "--apply" in args
    args = [a for a in args if a != "--apply"]
    if len(args) != 1:
        raise SystemExit(__doc__)
    root = Path(args[0])

    retrofit = [f for f in root.rglob("*.smali") if RETROFIT_MARKER in f.read_text(errors="ignore")]
    if len(retrofit) != 1:
        raise SystemExit(f"expected one Retrofit class, found {len(retrofit)}: {retrofit}")
    retrofit_class = class_name(retrofit[0].read_text())
    smali_dir = retrofit[0].parts[len(root.parts)]
    print(f"Retrofit: {retrofit_class} ({retrofit[0]})")

    handlers = []
    for f in (root / smali_dir).rglob("*.smali"):
        text = f.read_text(errors="ignore")
        if ".implements Ljava/lang/reflect/InvocationHandler;" in text and f":{retrofit_class}\n" in text \
                and INVOKE_HEADER in text:
            handlers.append(f)
    if len(handlers) != 1:
        raise SystemExit(f"expected one Retrofit InvocationHandler, found {len(handlers)}: {handlers}")
    handler = handlers[0]
    text = handler.read_text()
    if "RetrofitGate;->gate" in text:
        print(f"{handler}: already patched")
        return
    if not any(MAP_GET in f.read_text(errors="ignore") for f in (root / smali_dir).rglob("*.smali")):
        raise SystemExit(f"{smali_dir} has no Map.get reference to reuse")

    start = text.index(INVOKE_HEADER)
    locals_match = re.compile(r'^\s*\.locals (\d+)\s*$', re.M).search(text, start)
    if not locals_match or int(locals_match.group(1)) < 1:
        raise SystemExit(f"{handler}: invoke has no local register to use")
    print(f"Handler: {class_name(text)} ({handler})")
    if apply:
        text = text[: locals_match.end()] + GATE + text[locals_match.end():]
        handler.write_text(text)
        print("patched")


if __name__ == "__main__":
    main()
