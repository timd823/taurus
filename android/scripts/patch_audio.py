#!/usr/bin/env python3
"""Hook Spotify's own system-equalizer announcement so the mod's audio effects attach to its session.

com.spotify.playbacknative.AudioEffectsListener is unobfuscated (JNI/native-facing, so R8 keeps it)
and is where Spotify broadcasts OPEN/CLOSE_AUDIO_EFFECT_CONTROL_SESSION with the real AudioTrack
session id. This adds a call to Effects.onSession(id, open?) at the top of its private
enableEqualizer(I)V / disableEqualizer(I)V.

Usage: patch_audio.py <decompiled-apktool-dir> [--apply]
"""
import re
import sys
from pathlib import Path

CLASS_PATH = "com/spotify/playbacknative/AudioEffectsListener.smali"
# One shared Effects.onSession(int, boolean) for both: classes2's method table has a single free
# slot, so two new method references would not fit.
HOOKS = [
    ("enableEqualizer", "0x1"),
    ("disableEqualizer", "0x0"),
]


def main() -> None:
    args = sys.argv[1:]
    apply = "--apply" in args
    args = [a for a in args if a != "--apply"]
    if len(args) != 1:
        raise SystemExit(__doc__)
    root = Path(args[0])
    path = next(root.glob(f"smali*/{CLASS_PATH}"), None)
    if path is None:
        raise SystemExit(f"{CLASS_PATH} not found in any smali folder")
    text = path.read_text()
    for method, target in HOOKS:
        pat = re.compile(r'(\.method private ' + method + r'\(I\)V\n\s*\.locals \d+\n)')
        matches = pat.findall(text)
        if len(matches) != 1:
            raise SystemExit(f"{method}(I)V: expected exactly one match, found {len(matches)}")
        print(f"{'PATCHED' if apply else 'FOUND'} {method}(I)V -> Effects.onSession(session, {target})")
        if apply:
            call = (f"\n    const/4 v0, {target}\n\n"
                    "    invoke-static {p1, v0}, Lcom/taurus/mod/audio/Effects;->onSession(IZ)V\n")
            text = pat.sub(lambda m: m.group(1) + call, text, count=1)
    if apply:
        path.write_text(text)


if __name__ == "__main__":
    main()
