#!/usr/bin/env python3
"""Find and neuter Spotify Android's ad-serving Esperanto RPC calls.

Spotify's Android client talks to most of its backend through "Esperanto": typed RPC calls
generated as one small Kotlin class per call, each calling a shared, unobfuscated method,
com.spotify.esperanto.esperanto.CoroutineClientBase.callSingle(serviceName, methodName,
request, continuation). The generated classes themselves get renamed every release by R8,
but the shape doesn't: a method matching the suspend-fun pattern that loads a literal
"spotify.ads.esperanto.proto.*" service-name string and hands it to callSingle.

That literal string is the stable fingerprint — same idea as find_application_hook.py, just
for ad calls instead of the app's entry point. This finds every such method across the whole
decompiled tree and patches each to check com.taurus.mod.Mod.isAdBlockEnabled() first, and if
so, return null (no suspension, so a plain `return-object` of null before `callSingle` ever
runs) instead of ever reaching the network. Downstream code already has to handle "no ad" as a
normal outcome, so a null response is a safe, boring no-op — the actual ad backend is never
contacted. Requires com/taurus/mod/Mod.smali (or its dex) to already be part of the build; run
after whatever step adds that class, not before.

Usage: patch_ad_calls.py <decompiled-apktool-dir> [--apply]
Without --apply, only reports what it would patch.
"""
import re
import sys
from pathlib import Path

SERVICE_PREFIX = "spotify.ads.esperanto.proto."
CALL_SIGNATURE = "Lcom/spotify/esperanto/esperanto/CoroutineClientBase;->callSingle("

# apktool/smali's dex writer has hit "Unsigned short value out of range: 65536" rebuilding these
# dex folders even for our own unrelated edits (a giant pre-existing generated enum's values()
# method, not anything we touch, but any edit that adds a new type/method pool entry to a dex
# already at the 64K-reference ceiling tips it over). Patched methods that land in one of these
# folders get the old unconditional template (no Lcom/taurus/mod/Mod; reference at all, so no new
# pool entries) instead of the toggle-gated one — always blocked, not togglable from Settings.
FRAGILE_SMALI_DIRS = {"smali_classes2", "smali_classes4"}

METHOD_RE = re.compile(
    r'^(\.method\b[^\n]*)\n(.*?)\n(\.end method)$', re.MULTILINE | re.DOTALL
)
LOCALS_RE = re.compile(r'^(\s*\.locals )(\d+)\s*$', re.MULTILINE)
SERVICE_STRING_RE = re.compile(r'const-string\s+\S+,\s*"(' + re.escape(SERVICE_PREFIX) + r'[^"]*)"')


def find_candidate_methods(text: str):
    for match in METHOD_RE.finditer(text):
        header, body, _ = match.groups()
        if CALL_SIGNATURE not in body:
            continue
        service_match = SERVICE_STRING_RE.search(body)
        if not service_match:
            continue
        if ")Ljava/lang/Object;" not in header:
            continue
        yield match, header, body, service_match.group(1)


def patch_method(full_match_text: str, header: str, body: str) -> str:
    # .locals must stay the first statement in the method body, so the short-circuit goes
    # right after it, not before it.
    locals_match = LOCALS_RE.search(body)
    if locals_match:
        count = max(int(locals_match.group(2)), 1)
        locals_line = f"{locals_match.group(1)}{count}"
        rest = body[: locals_match.start()] + body[locals_match.end():]
    else:
        locals_line = "    .locals 1"
        rest = body
    # Gated on the toggle in the mod's settings screen (Mod.init caches it once at launch, same
    # as the iOS side's "switches are read at launch" convention) instead of always blocking.
    short_circuit = (
        "\n\n    invoke-static {}, Lcom/taurus/mod/Mod;->isAdBlockEnabled()Z\n\n"
        "    move-result v0\n\n"
        "    if-eqz v0, :taurus_ad_block_skip\n\n"
        "    const/4 v0, 0x0\n\n"
        "    return-object v0\n\n"
        "    :taurus_ad_block_skip\n"
    )
    return f"{header}\n{locals_line}{short_circuit}{rest}\n.end method"


def main() -> None:
    args = sys.argv[1:]
    apply = "--apply" in args
    args = [a for a in args if a != "--apply"]
    if len(args) != 1:
        raise SystemExit(__doc__)
    root = Path(args[0])

    patched = 0
    for smali_file in root.rglob("*.smali"):
        text = smali_file.read_text()
        candidates = list(find_candidate_methods(text))
        if not candidates:
            continue
        new_text = text
        for match, header, body, service in reversed(candidates):
            method_name = re.search(r'\.method\b.*?\b(\w+)\(', header).group(1)
            print(f"{smali_file}: {method_name}(...) -> {service}")
            if apply:
                replacement = patch_method(match.group(0), header, body)
                new_text = new_text[: match.start()] + replacement + new_text[match.end():]
            patched += 1
        if apply and new_text != text:
            smali_file.write_text(new_text)

    print(f"\n{patched} ad RPC call(s) {'patched' if apply else 'found (dry run, pass --apply to patch)'}")


if __name__ == "__main__":
    main()
