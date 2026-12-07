#!/usr/bin/env python3
"""Hook Spotify's lyrics pipeline so tracks without Spotify lyrics get LRCLIB lyrics instead.

Two structural patches (no hardcoded obfuscated names; both anchors are strings/annotations that
survive R8):

1. The "does this track have lyrics" check: the one method taking a ContextTrack, returning
   boolean, that reads the metadata key "has_lyrics". Patched to remember the track
   (LyricsHook.noteTrack) and, if the Lyrics toggle is on, answer true so Spotify always tries the
   lyrics request instead of hiding lyrics up front.
2. The lyrics requests: the Retrofit interfaces whose methods carry the annotation values
   "color-lyrics/v3/track/{trackId}" and "color-lyrics/v2/track/{trackId}" (and their download/
   twins, which keep lyrics for offline). Every call site gets the returned Single wrapped in
   LyricsHook.wrap (v3's LyricsWrapperResponse) or LyricsHook.wrapV2 (v2's ColorLyricsResponse),
   which put the sources' lyrics in when Spotify has none or only line-timed ones. Spotify 9.2.8's
   lyrics screen asks v2; v3 has no caller there that runs, so both are wrapped.

Usage: patch_lyrics.py <decompiled-apktool-dir> [--apply]
"""
import re
import sys
from pathlib import Path

HAS_LYRICS = '"has_lyrics"'
ENDPOINT = "color-lyrics/v3/track/{trackId}"
# (endpoint, LyricsHook method). The download ones are the requests Spotify makes to keep a song's lyrics
# for offline (downloaded songs): wrapped the same way, so what it stores is word timed too.
ENDPOINTS = [
    (ENDPOINT, "wrap"),
    ("color-lyrics/v3/download/track/{trackId}", "wrap"),
    ("color-lyrics/v2/track/{trackId}", "wrapV2"),
    ("color-lyrics/v2/download/track/{trackId}", "wrapV2"),
]

METHOD_RE = re.compile(r'^(\.method\b[^\n]*)\n(.*?)\n(\.end method)$', re.MULTILINE | re.DOTALL)
LOCALS_RE = re.compile(r'^(\s*\.locals )(\d+)\s*$', re.MULTILINE)


def find_has_lyrics(root: Path):
    for f in root.rglob("*.smali"):
        text = f.read_text()
        if HAS_LYRICS not in text:
            continue
        for m in METHOD_RE.finditer(text):
            header, body = m.group(1), m.group(2)
            if (HAS_LYRICS in body and "Lcom/spotify/player/model/ContextTrack;)Z" in header
                    and "->metadata()" in body):
                yield f, text, m


def patch_has_lyrics(text: str, m) -> str:
    header, body = m.group(1), m.group(2)
    lm = LOCALS_RE.search(body)
    count = max(int(lm.group(2)), 1)
    rest = body[: lm.start()] + body[lm.end():]
    # p1 is the ContextTrack (instance method: p0 = this).
    inject = (
        f"{lm.group(1)}{count}\n\n"
        "    invoke-static {p1}, Lcom/taurus/mod/lyrics/LyricsHook;->noteTrack(Ljava/lang/Object;)V\n\n"
        "    sget-boolean v0, Lcom/taurus/mod/Mod;->lyrics:Z\n\n"
        "    if-eqz v0, :taurus_lyrics_skip\n\n"
        "    const/4 v0, 0x1\n\n"
        "    return v0\n\n"
        "    :taurus_lyrics_skip\n"
    )
    return text[: m.start()] + f"{header}\n{inject}{rest}\n.end method" + text[m.end():]


def find_endpoint_method(root: Path, endpoint: str = ENDPOINT):
    quoted = '"' + endpoint + '"'
    for f in root.rglob("*.smali"):
        text = f.read_text()
        if quoted not in text or ".class public interface abstract" not in text:
            continue
        cls = re.search(r'^\.class .*? (L[^;]+;)', text, re.MULTILINE).group(1)
        for m in METHOD_RE.finditer(text):
            if quoted in m.group(2):
                name_desc = re.search(r'\.method .*? (\w+\(.*)$', m.group(1)).group(1)
                return cls, name_desc
    return None


def reg_num(token: str, locals_count: int, params: int) -> int:
    return int(token[1:]) if token[0] == 'v' else locals_count + int(token[1:])


def patch_call_sites(root: Path, cls: str, name_desc: str, apply: bool, hook: str = "wrap") -> int:
    target = f"{cls}->{name_desc}"
    call_re = re.compile(
        r'^(\s*invoke-interface(?:/range)? \{([^}]*)\}, ' + re.escape(target) + r')\n(?:\s*\.line \d+\n)*\s*move-result-object (\S+)\n',
        re.MULTILINE)
    n = 0
    for f in root.rglob("*.smali"):
        text = f.read_text()
        if target not in text:
            continue
        new, count = text, 0
        for m in reversed(list(call_re.finditer(text))):
            args = m.group(2)
            if '..' in args:
                a, b = [t.strip() for t in args.split('..')]
                first = a
                prefix = a[0]
                second = f"{prefix}{int(a[1:]) + 1}"
            else:
                toks = [t.strip() for t in args.split(',')]
                second = toks[1]
            dest = m.group(3)
            # Find the enclosing method's .locals to resolve p-registers to a numeric register.
            head = text[: m.start()]
            meth = head.rfind("\n.method")
            lm = LOCALS_RE.search(text, meth)
            loc = int(lm.group(2))
            for r in (dest, second):
                if reg_num(r, loc, 0) > 15:
                    raise SystemExit(f"{f}: register {r} is above v15, invoke-static would not encode; patch needs /range handling")
            wrap = (
                f"    invoke-static {{{dest}, {second}}}, Lcom/taurus/mod/lyrics/LyricsHook;->{hook}(Ljava/lang/Object;Ljava/lang/String;)Ljava/lang/Object;\n\n"
                f"    move-result-object {dest}\n\n"
                f"    check-cast {dest}, Lio/reactivex/rxjava3/core/Single;\n\n"
            )
            end = m.end()
            new = new[:end] + wrap + new[end:]
            count += 1
            print(f"{f}: wrapped call to {target} (result {dest}, id {second})")
        if count:
            n += count
            if apply:
                f.write_text(new)
    return n


def main() -> None:
    args = sys.argv[1:]
    apply = "--apply" in args
    args = [a for a in args if a != "--apply"]
    if len(args) != 1:
        raise SystemExit(__doc__)
    root = Path(args[0])

    hits = list(find_has_lyrics(root))
    print(f"has_lyrics check: {len(hits)} match(es)")
    for f, text, m in hits:
        print(f"  {f}: {m.group(1).strip()}")
        if apply:
            f.write_text(patch_has_lyrics(text, m))

    n = 0
    for endpoint, hook in ENDPOINTS:
        ep = find_endpoint_method(root, endpoint)
        if not ep:
            print(f"{endpoint}: none in this build")
            continue
        print(f"{endpoint}: {ep[0]}->{ep[1]}")
        c = patch_call_sites(root, ep[0], ep[1], apply, hook)
        print(f"  {c} call site(s) {'patched' if apply else 'found (dry run)'} with LyricsHook.{hook}")
        if "/download/" not in endpoint:
            n += c
    if len(hits) != 1 or n < 1:
        raise SystemExit("unexpected match count; refusing to treat this as a clean patch")


if __name__ == "__main__":
    main()
