#!/usr/bin/env python3
"""Hand Spotify's player over to the mod: its state, its media session and its audio output.

1. com.spotify.player.model.AutoValue_PlayerState (unobfuscated: the player model is a public API):
   at the end of its private constructor, `sput-object p0` into Captured.playerState. classes2, where
   it lives, has no free method slot, so a field write, not a call; PlayerWatch reads it once a second.
2. Every `MediaSession.setMetadata(MediaMetadata)` call (the framework class, so stable): the session
   is written into Captured.session just before, for PlayerControl's skipToNext.
3. com.spotify.playbacknative.AudioTrackAdapterImpl(AudioTrack) (unobfuscated, JNI-facing): calls
   SpeedPitch.onTrack(track) after the super constructor. classes10 has room for the call.

Usage: patch_player.py <decompiled-apktool-dir> [--apply]
"""
import re
import sys
from pathlib import Path

STATE = "com/spotify/player/model/AutoValue_PlayerState.smali"
ADAPTER = "com/spotify/playbacknative/AudioTrackAdapterImpl.smali"
SET_METADATA = re.compile(
    r"^(\s*)invoke-virtual \{([vp]\d+), [vp]\d+\}, Landroid/media/session/MediaSession;->setMetadata\(Landroid/media/MediaMetadata;\)V$",
    re.M)


def one(root: Path, rel: str) -> Path:
    hits = list(root.glob(f"smali*/{rel}"))
    if len(hits) != 1:
        raise SystemExit(f"{rel}: expected one copy, found {len(hits)}")
    return hits[0]


def patch_state(root: Path, apply: bool) -> None:
    path = one(root, STATE)
    text = path.read_text()
    start = text.find(".method private constructor <init>(J")
    if start < 0:
        raise SystemExit("AutoValue_PlayerState: private constructor not found")
    end = text.find(".end method", start)
    body = text[start:end]
    if body.count("return-void") != 1:
        raise SystemExit("AutoValue_PlayerState: constructor has more than one return")
    print(f"{'PATCHED' if apply else 'FOUND'} AutoValue_PlayerState.<init> -> Captured.playerState")
    if apply:
        body = body.replace("    return-void",
                            "    sput-object p0, Lcom/taurus/mod/player/Captured;->playerState:Ljava/lang/Object;\n\n    return-void")
        path.write_text(text[:start] + body + text[end:])


def patch_sessions(root: Path, apply: bool) -> None:
    count = 0
    for path in root.glob("smali*/**/*.smali"):
        text = path.read_text()
        if "MediaSession;->setMetadata(Landroid/media/MediaMetadata;)V" not in text:
            continue
        new, n = SET_METADATA.subn(
            lambda m: (f"{m.group(1)}sput-object {m.group(2)}, "
                       "Lcom/taurus/mod/player/Captured;->session:Landroid/media/session/MediaSession;\n\n"
                       + m.group(0)), text)
        if n == 0:
            continue
        count += n
        print(f"{'PATCHED' if apply else 'FOUND'} {path.relative_to(root)}: {n} setMetadata call(s) -> Captured.session")
        if apply:
            path.write_text(new)
    if count == 0:
        raise SystemExit("no MediaSession.setMetadata call found")


def patch_adapter(root: Path, apply: bool) -> None:
    path = one(root, ADAPTER)
    text = path.read_text()
    pat = re.compile(r"(\.method public constructor <init>\(Landroid/media/AudioTrack;\)V\n\s*\.locals \d+\n"
                     r"(?:\s*\.line \d+\n)*\s*invoke-direct \{p0\}, Ljava/lang/Object;-><init>\(\)V\n)")
    if len(pat.findall(text)) != 1:
        raise SystemExit("AudioTrackAdapterImpl(AudioTrack): constructor not in the expected shape")
    print(f"{'PATCHED' if apply else 'FOUND'} AudioTrackAdapterImpl.<init> -> SpeedPitch.onTrack")
    if apply:
        text = pat.sub(lambda m: m.group(1) + "\n    invoke-static {p1}, Lcom/taurus/mod/player/SpeedPitch;->onTrack(Landroid/media/AudioTrack;)V\n",
                       text, count=1)
        path.write_text(text)


def main() -> None:
    args = sys.argv[1:]
    apply = "--apply" in args
    args = [a for a in args if a != "--apply"]
    if len(args) != 1:
        raise SystemExit(__doc__)
    root = Path(args[0])
    patch_state(root, apply)
    patch_sessions(root, apply)
    patch_adapter(root, apply)


if __name__ == "__main__":
    main()
