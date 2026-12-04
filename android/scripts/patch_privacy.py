#!/usr/bin/env python3
"""Disable the tracking SDKs that turned out to be bundled and live in this Spotify build.

Unlike the ad calls, these are known, real third-party library classes with stable names
(Comscore and Google's advertising-id client aren't obfuscated — only Spotify's own code and
whatever bundled libraries lack consumer keep-rules are). So this patches them by name rather
than by structural search; re-check these paths still exist whenever the Spotify version
changes, same as you'd check any hardcoded reference.

Both patches are gated on com.taurus.mod.Mod.privacy (the settings screen's Privacy
toggle), and count what they stop in com.taurus.mod.adblock.Counters.trackers (a field
increment: no new method reference).

Manifest-only opt-outs (Firebase Analytics/Crashlytics, Facebook) are applied separately by
editing AndroidManifest.xml directly — see PLAN.md's Privacy section — not by this script, and
aren't gated by the toggle (changing them needs a full rebuild, not a runtime check anyway).

Usage: patch_privacy.py <decompiled-apktool-dir> [--apply]
"""
import sys
from pathlib import Path

COMSCORE_PATH = "smali/com/comscore/Analytics.smali"
COMSCORE_OLD = """.method public static start(Landroid/content/Context;)V
    .locals 2

    .line 1"""
COMSCORE_NEW = """.method public static start(Landroid/content/Context;)V
    .locals 2

    sget-boolean v0, Lcom/taurus/mod/Mod;->privacy:Z

    if-eqz v0, :taurus_privacy_skip_comscore

    sget v0, Lcom/taurus/mod/adblock/Counters;->trackers:I

    add-int/lit8 v0, v0, 0x1

    sput v0, Lcom/taurus/mod/adblock/Counters;->trackers:I

    return-void

    :taurus_privacy_skip_comscore

    .line 1"""

AD_ID_PATH = "smali/com/google/android/gms/ads/identifier/AdvertisingIdClient.smali"
AD_ID_OLD = """.method public static getAdvertisingIdInfo(Landroid/content/Context;)Lcom/google/android/gms/ads/identifier/AdvertisingIdClient$Info;
    .locals 9

    .line 1"""
AD_ID_NEW = """.method public static getAdvertisingIdInfo(Landroid/content/Context;)Lcom/google/android/gms/ads/identifier/AdvertisingIdClient$Info;
    .locals 9

    sget-boolean v0, Lcom/taurus/mod/Mod;->privacy:Z

    if-eqz v0, :taurus_privacy_skip_adid

    sget v0, Lcom/taurus/mod/adblock/Counters;->trackers:I

    add-int/lit8 v0, v0, 0x1

    sput v0, Lcom/taurus/mod/adblock/Counters;->trackers:I

    new-instance v0, Lcom/google/android/gms/ads/identifier/AdvertisingIdClient$Info;

    const-string v1, "00000000-0000-0000-0000-000000000000"

    const/4 v2, 0x1

    invoke-direct {v0, v1, v2}, Lcom/google/android/gms/ads/identifier/AdvertisingIdClient$Info;-><init>(Ljava/lang/String;Z)V

    return-object v0

    :taurus_privacy_skip_adid

    .line 1"""

PATCHES = [
    ("Comscore Analytics.start()", COMSCORE_PATH, COMSCORE_OLD, COMSCORE_NEW),
    ("Google AdvertisingIdClient.getAdvertisingIdInfo()", AD_ID_PATH, AD_ID_OLD, AD_ID_NEW),
]


def main() -> None:
    args = sys.argv[1:]
    apply = "--apply" in args
    args = [a for a in args if a != "--apply"]
    if len(args) != 1:
        raise SystemExit(__doc__)
    root = Path(args[0])

    for label, rel_path, old, new in PATCHES:
        path = root / rel_path
        if not path.is_file():
            print(f"SKIP {label}: {rel_path} not found (class renamed, removed, or not bundled this version)")
            continue
        text = path.read_text()
        count = text.count(old)
        if count != 1:
            print(f"SKIP {label}: expected pattern not found exactly once in {rel_path} (found {count})")
            continue
        print(f"{'PATCHED' if apply else 'FOUND'} {label} ({rel_path})")
        if apply:
            path.write_text(text.replace(old, new, 1))


if __name__ == "__main__":
    main()
