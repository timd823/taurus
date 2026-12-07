#!/usr/bin/env python3
"""Apply AndroidManifest.xml edits that aren't smali patches: SDK opt-out meta-data flags and the
mod's own Settings activity entry. Run after the fresh decompile, before `apktool b`.

Usage: patch_manifest.py <decompiled-apktool-dir> [--apply]
"""
import re
import sys
from pathlib import Path

META_DATA_FLAGS = [
    ('firebase_crashlytics_collection_enabled', 'false'),
    ('firebase_analytics_collection_deactivated', 'true'),
    ('firebase_performance_collection_enabled', 'false'),
    ('com.facebook.sdk.AdvertiserIDCollectionEnabled', 'false'),
]

SETTINGS_ACTIVITY = '''    <activity android:name="com.taurus.mod.SettingsActivity" android:exported="true" android:label="Taurus Mod" android:icon="@mipmap/ic_launcher" android:theme="@style/Theme.Glue">
        <intent-filter>
            <action android:name="android.intent.action.MAIN"/>
            <category android:name="android.intent.category.LAUNCHER"/>
        </intent-filter>
    </activity>
</application>'''


def ensure_meta_data(text: str, name: str, value: str) -> tuple[str, str]:
    existing = re.search(
        rf'<meta-data\s+android:name="{re.escape(name)}"\s+android:value="([^"]*)"\s*/>',
        text,
    )
    if existing:
        if existing.group(1) == value:
            return text, "SKIP (already set)"
        return (
            text[: existing.start()]
            + f'<meta-data android:name="{name}" android:value="{value}"/>'
            + text[existing.end():]
        ), "PATCHED (changed value)"
    tag = f'    <meta-data android:name="{name}" android:value="{value}"/>\n</application>'
    if "</application>" not in text:
        return text, "SKIP (</application> not found)"
    return text.replace("</application>", tag, 1), "ADDED"


def ensure_settings_activity(text: str) -> tuple[str, str]:
    if "com.taurus.mod.SettingsActivity" in text:
        return text, "SKIP (already present)"
    if "</application>" not in text:
        return text, "SKIP (</application> not found)"
    return text.replace("</application>", SETTINGS_ACTIVITY, 1), "ADDED"


INSTALL_PERMISSION = "android.permission.REQUEST_INSTALL_PACKAGES"


def ensure_install_permission(text: str) -> tuple[str, str]:
    """Taurus installs its own updates (App/Updater.java, PackageInstaller): Android asks for this."""
    if INSTALL_PERMISSION in text:
        return text, "SKIP (already present)"
    if "<application" not in text:
        return text, "SKIP (<application not found)"
    tag = f'<uses-permission android:name="{INSTALL_PERMISSION}"/>\n    <application'
    return text.replace("<application", tag, 1), "ADDED"


def main() -> None:
    args = sys.argv[1:]
    apply = "--apply" in args
    args = [a for a in args if a != "--apply"]
    if len(args) != 1:
        raise SystemExit(__doc__)
    manifest_path = Path(args[0]) / "AndroidManifest.xml"
    text = manifest_path.read_text()

    for name, value in META_DATA_FLAGS:
        text, status = ensure_meta_data(text, name, value)
        print(f"{status}: meta-data {name}={value}")

    text, status = ensure_settings_activity(text)
    print(f"{status}: com.taurus.mod.SettingsActivity activity entry")

    text, status = ensure_install_permission(text)
    print(f"{status}: {INSTALL_PERMISSION}")

    if apply:
        manifest_path.write_text(text)
        print("\nWritten.")
    else:
        print("\nDry run (pass --apply to write).")


if __name__ == "__main__":
    main()
