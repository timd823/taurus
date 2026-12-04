#!/usr/bin/env python3
"""Let Edit info replace what Spotify tells Android about the song playing.

Spotify hands its now-playing metadata to Android in two places, both calls to the framework's
MediaSession.setMetadata(MediaMetadata) and both the last thing their method does (patch_player.py
found them too). Before each call this puts:

    sget-object v0, Lcom/taurus/mod/edits/TrackEdits;->gate:Ljava/util/Map;
    if-eqz v0, :pass
    invoke-interface {v0, <metadata>}, Ljava/util/Map;->get(Ljava/lang/Object;)Ljava/lang/Object;
    move-result-object v0
    if-eqz v0, :pass
    check-cast v0, Landroid/media/MediaMetadata;
    move-object <metadata>, v0

so com.taurus.mod.edits.TrackEdits can answer an edited copy (Map.get is already referenced in those dex
files; one of them has a full method table). v0 is free there: the call is followed by return-void, and a
method with no local gets one. The lock screen, the notification, Bluetooth and car displays then show the
edit; Spotify's own screens are not touched.

Usage: patch_track_edits.py <decompiled-apktool-dir> [--apply]
"""
import re
import sys
from pathlib import Path

CALL_RE = re.compile(
    r'^(?P<indent>\s*)invoke-virtual \{(?P<session>[vp]\d+), (?P<meta>[vp]\d+)\}, '
    r'Landroid/media/session/MediaSession;->setMetadata\(Landroid/media/MediaMetadata;\)V\n'
    r'(?P<after>(?:\s*\n|\s*\.line \d+\n)*)\s*return-void', re.M)
METHOD_RE = re.compile(r'^\.method[^\n]*\n.*?^\.end method', re.M | re.S)
LOCALS_RE = re.compile(r'^(\s*\.locals )(\d+)\s*$', re.M)
MAP_GET = "Ljava/util/Map;->get(Ljava/lang/Object;)Ljava/lang/Object;"


def gate(meta: str, n: int) -> str:
    return (
        f"    sget-object v0, Lcom/taurus/mod/edits/TrackEdits;->gate:Ljava/util/Map;\n\n"
        f"    if-eqz v0, :taurus_edit_pass_{n}\n\n"
        f"    invoke-interface {{v0, {meta}}}, {MAP_GET}\n\n"
        f"    move-result-object v0\n\n"
        f"    if-eqz v0, :taurus_edit_pass_{n}\n\n"
        f"    check-cast v0, Landroid/media/MediaMetadata;\n\n"
        f"    move-object {meta}, v0\n\n"
        f"    :taurus_edit_pass_{n}\n"
    )


def main() -> None:
    args = sys.argv[1:]
    apply = "--apply" in args
    args = [a for a in args if a != "--apply"]
    if len(args) != 1:
        raise SystemExit(__doc__)
    root = Path(args[0])
    patched = 0
    for f in root.rglob("*.smali"):
        text = f.read_text(errors="ignore")
        if "MediaSession;->setMetadata(Landroid/media/MediaMetadata;)V" not in text or "TrackEdits;->gate" in text:
            continue
        dex_dir = f.parts[len(root.parts)]
        out = []
        last = 0
        for method in METHOD_RE.finditer(text):
            body = method.group(0)
            calls = list(CALL_RE.finditer(body))
            if not calls:
                continue
            if any(c.group("meta") == "v0" for c in calls):
                print(f"SKIP {f}: metadata in v0")
                continue
            new_body = body
            for c in reversed(calls):
                patched += 1
                new_body = new_body[: c.start()] + gate(c.group("meta"), patched) + new_body[c.start():]
            locals_match = LOCALS_RE.search(new_body)
            if int(locals_match.group(2)) < 1:
                new_body = new_body[: locals_match.start()] + f"{locals_match.group(1)}1" + new_body[locals_match.end():]
            out.append(text[last: method.start()])
            out.append(new_body)
            last = method.end()
            print(f"{'PATCHED' if apply else 'FOUND'} {f.relative_to(root)}: {len(calls)} setMetadata call(s)")
        if out and apply:
            if not any(MAP_GET in p.read_text(errors="ignore") for p in (root / dex_dir).rglob("*.smali")):
                raise SystemExit(f"{dex_dir} has no Map.get reference to reuse")
            out.append(text[last:])
            f.write_text("".join(out))
    if patched == 0:
        raise SystemExit("no setMetadata call followed by return-void found")


if __name__ == "__main__":
    main()
