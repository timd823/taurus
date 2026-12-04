#!/usr/bin/env python3
"""Tell Vibration on controls when Spotify's player is sent a command.

Spotify's full player is drawn by Compose: its play/pause, skip, shuffle and repeat buttons are no views
with a resource id, so ControlHaptics cannot find them under the finger. Whatever draws them, a tap ends in
one of the player's command objects, whose AutoValue classes keep their names
(com.spotify.player.model.command.AutoValue_PauseCommand, ...). Right after the super call of each one's
constructor this puts:

    sget-object vN, Lcom/taurus/mod/haptics/ControlHaptics;->gate:Ljava/util/Map;
    if-eqz vN, :pass
    invoke-interface {vN, p0, p0}, Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    :pass

with vN a new local of its own, so nothing of the constructor's is touched. Map.put is already referenced in
that dex file (its method table is full), and ControlHaptics' map decides: a tick only when a finger lifted
in Spotify's window a moment before, so a skip from Bluetooth, the notification or the car stays silent.

Usage: patch_commands.py <decompiled-apktool-dir> [--apply]
"""
import re
import sys
from pathlib import Path

COMMANDS = ["Pause", "Resume", "SkipToNextTrack", "SkipToPrevTrack", "SetShufflingContext",
            "SetRepeatingContext", "SetRepeatingTrack"]
MAP_PUT = "Ljava/util/Map;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;"
CTOR_RE = re.compile(r'^\.method private constructor <init>\((?P<params>[^)]*)\)V\n.*?^\.end method', re.M | re.S)
LOCALS_RE = re.compile(r'^(\s*\.locals )(\d+)\s*$', re.M)
PARAM_RE = re.compile(r'\[*(?:L[^;]+;|[ZBSCIF])|\[*[JD]')


def register_count(params: str) -> int:
    n = 1  # this
    for p in PARAM_RE.findall(params):
        n += 2 if p in ("J", "D") else 1
    return n


def main() -> None:
    args = sys.argv[1:]
    apply = "--apply" in args
    args = [a for a in args if a != "--apply"]
    if len(args) != 1:
        raise SystemExit(__doc__)
    root = Path(args[0])
    patched = 0
    for name in COMMANDS:
        hits = list(root.glob(f"smali*/com/spotify/player/model/command/AutoValue_{name}Command.smali"))
        if len(hits) != 1:
            raise SystemExit(f"AutoValue_{name}Command: {len(hits)} file(s)")
        f = hits[0]
        text = f.read_text()
        if "ControlHaptics;->gate" in text:
            continue
        ctor = CTOR_RE.search(text)
        if ctor is None:
            raise SystemExit(f"{f}: no private constructor")
        body = ctor.group(0)
        sup = re.search(rf'^\s*invoke-direct \{{p0\}}, Lcom/spotify/player/model/command/{name}Command;-><init>\(\)V\n',
                        body, re.M)
        if sup is None:
            raise SystemExit(f"{f}: no super call")
        locals_match = LOCALS_RE.search(body)
        reg = int(locals_match.group(2))
        if reg + register_count(ctor.group("params")) > 16:
            raise SystemExit(f"{f}: p0 past v15, needs a range call")
        label = f":taurus_cmd_pass_{patched}"
        gate = (f"\n    sget-object v{reg}, Lcom/taurus/mod/haptics/ControlHaptics;->gate:Ljava/util/Map;\n\n"
                f"    if-eqz v{reg}, {label}\n\n"
                f"    invoke-interface {{v{reg}, p0, p0}}, {MAP_PUT}\n\n"
                f"    {label}\n")
        new_body = body[: sup.end()] + gate + body[sup.end():]
        new_body = (new_body[: locals_match.start()] + f"{locals_match.group(1)}{reg + 1}"
                    + new_body[locals_match.end():])
        dex_dir = root / f.parts[len(root.parts)]
        if apply:
            if not any(MAP_PUT in p.read_text(errors="ignore") for p in dex_dir.rglob("*.smali")):
                raise SystemExit(f"{dex_dir.name} has no Map.put reference to reuse")
            f.write_text(text[: ctor.start()] + new_body + text[ctor.end():])
        patched += 1
        print(f"{'PATCHED' if apply else 'FOUND'} {f.relative_to(root)}")
    print(f"{patched} player command(s)")


if __name__ == "__main__":
    main()
