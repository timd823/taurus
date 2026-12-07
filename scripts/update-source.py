#!/usr/bin/env python3
"""Write the Taurus sources sideloaders read (FlareStore, Feather, SideStore, AltStore, ESign) from the
GitHub releases of this repository, so a new release or pre-release shows as an update there.

Every release that is not a draft, whose tag is taurus-<version>-spotify-<spotify> and that has a
Taurus-*.ipa asset is a version; the newest version first, pre-releases included. Its notes are the
release's changelog section. The build workflow runs this after it publishes a release and commits the
two files back; they are read from raw.githubusercontent.com.

  altstore-source.json  the AltStore source format: FlareStore, Feather, SideStore and AltStore
  esign-source.json     ESign's older format: the newest version only

The version in a source is Taurus's, and so is the app's own CFBundleShortVersionString (scripts/pipeline.sh),
so a sideloader comparing the two sees each new build as an update; Spotify gets its own version back at
launch (tweak/Sources/Core/SGSpotifyVersion.m).

Usage: update-source.py <releases.json> <repository> [<out-dir>]
"""
import json
import re
import sys
from pathlib import Path

TAG_RE = re.compile(r"^taurus-(\d+(?:\.\d+)*)-spotify-")
IPA_RE = re.compile(r"^Taurus-.*\.ipa$")
ICON = "https://thumb.wikimedia.org/wikipedia/commons/thumb/7/74/Spotify_App_Logo.svg/960px-Spotify_App_Logo.svg.png"
TINT = "0A4B00"
BUNDLE = "app.lake9674.aquila8809"  # the IPA's, as the workflow sets it (BUNDLE_ID)
MIN_OS = "16.1"
DESCRIPTION = ("Spotify 9.2.2 with the Taurus tweak. The Redesigned UI requires iOS 26; the native UI supports "
               "iOS 16.1 and later.")


def version_key(version: str) -> tuple:
    return tuple(int(part) for part in version.split("."))


def notes_of(body: str, prerelease: bool) -> str:
    lines = []
    for raw in (body or "").splitlines():
        line = raw.strip()
        if not line or line.startswith("## ") or line.startswith("Unsigned IPA"):
            continue
        if line.startswith("### "):
            line = "\n" + line[4:]
        elif line.startswith(("* ", "- ")):
            line = "• " + line[2:]
        lines.append(line)
    text = "\n".join(lines).strip()
    if prerelease:
        text = ("Pre-release.\n\n" + text).strip()
    return text


def versions_from(releases: list) -> list:
    versions = []
    for release in releases:
        if not isinstance(release, dict) or release.get("draft"):
            continue
        match = TAG_RE.match(release.get("tag_name") or "")
        if not match:
            continue
        ipa = next((a for a in release.get("assets") or [] if IPA_RE.match(a.get("name") or "")), None)
        if not ipa:
            continue
        versions.append({
            "version": match.group(1),
            "date": release.get("published_at") or release.get("created_at"),
            "localizedDescription": notes_of(release.get("body"), bool(release.get("prerelease"))),
            "downloadURL": ipa["browser_download_url"],
            "size": ipa.get("size") or 0,
            "minOSVersion": MIN_OS,
        })
    versions.sort(key=lambda v: version_key(v["version"]), reverse=True)
    return versions


def main() -> None:
    if len(sys.argv) not in (3, 4):
        raise SystemExit(__doc__)
    releases = json.loads(Path(sys.argv[1]).read_text())
    repository = sys.argv[2]
    out = Path(sys.argv[3] if len(sys.argv) == 4 else ".")
    versions = versions_from(releases)
    if not versions:
        raise SystemExit("no Taurus release with an IPA")
    owner = repository.split("/")[0].lower()
    website = f"https://github.com/{repository}"

    altstore = {
        "name": "Taurus",
        "identifier": f"io.github.{owner}.taurus",
        "subtitle": "Taurus for Spotify 9.2.2, releases and pre-releases",
        "iconURL": ICON,
        "website": website,
        "tintColor": TINT,
        "apps": [{
            "name": "Taurus",
            "bundleIdentifier": BUNDLE,
            "developerName": owner,
            "subtitle": "Spotify 9.2.2 with Taurus",
            "localizedDescription": DESCRIPTION,
            "iconURL": ICON,
            "tintColor": TINT,
            "versions": versions,
            # The fields of the format's first version, read by older sideloaders.
            "version": versions[0]["version"],
            "versionDate": versions[0]["date"],
            "versionDescription": versions[0]["localizedDescription"],
            "downloadURL": versions[0]["downloadURL"],
            "size": versions[0]["size"],
            "appPermissions": {},
        }],
        "news": [],
    }
    esign = {
        "name": "Taurus",
        "identifier": f"io.github.{owner}.taurus",
        "apps": [{
            "name": "Taurus",
            "bundleIdentifier": BUNDLE,
            "version": versions[0]["version"],
            "versionDate": versions[0]["date"],
            "size": versions[0]["size"],
            "downloadURL": versions[0]["downloadURL"],
            "localizedDescription": versions[0]["localizedDescription"] or DESCRIPTION,
            "iconURL": ICON,
        }],
    }
    (out / "altstore-source.json").write_text(json.dumps(altstore, indent=2, ensure_ascii=False) + "\n")
    (out / "esign-source.json").write_text(json.dumps(esign, indent=2, ensure_ascii=False) + "\n")
    print(f"source: {len(versions)} version(s), newest {versions[0]['version']}")


if __name__ == "__main__":
    main()
