#!/usr/bin/env python3
"""Remove an earlier Taurus injection from an IPA before rebuilding it."""

import argparse
import plistlib
import struct
import zipfile
from pathlib import PurePosixPath


TARGETS = {"spotifyglass.dylib", "spotifyglassappgroups.dylib"}
DYLIB_COMMANDS = {0xC, 0x18, 0x1F, 0x20, 0x23}


def strip_load_commands(binary: bytes) -> tuple[bytes, list[str]]:
    if len(binary) < 32 or struct.unpack_from("<I", binary)[0] != 0xFEEDFACF:
        raise ValueError("Spotify executable is not a thin 64-bit little-endian Mach-O")

    ncmds, sizeofcmds = struct.unpack_from("<II", binary, 16)
    start, end = 32, 32 + sizeofcmds
    if end > len(binary):
        raise ValueError("Mach-O load-command table extends past the executable")

    kept = []
    removed = []
    offset = start
    for _ in range(ncmds):
        if offset + 8 > end:
            raise ValueError("truncated Mach-O load command")
        command, size = struct.unpack_from("<II", binary, offset)
        if size < 8 or offset + size > end:
            raise ValueError("invalid Mach-O load command size")
        raw = binary[offset : offset + size]
        remove = False
        if command & 0x7FFFFFFF in DYLIB_COMMANDS and size >= 24:
            name_offset = struct.unpack_from("<I", raw, 8)[0]
            if 0 < name_offset < size:
                name = raw[name_offset:].split(b"\0", 1)[0].decode("utf-8", "replace")
                if PurePosixPath(name).name.lower() in TARGETS:
                    removed.append(name)
                    remove = True
        if not remove:
            kept.append(raw)
        offset += size

    if offset != end:
        raise ValueError("Mach-O load-command sizes do not match the header")

    table = b"".join(kept)
    patched = bytearray(binary)
    struct.pack_into("<II", patched, 16, len(kept), len(table))
    patched[start:end] = table + b"\0" * (sizeofcmds - len(table))
    return bytes(patched), removed


def clean_ipa(source: str, destination: str) -> list[str]:
    with zipfile.ZipFile(source) as archive:
        app_roots = sorted({name.split("/", 2)[1] for name in archive.namelist()
                            if name.startswith("Payload/") and ".app/" in name})
        if not app_roots:
            raise ValueError("IPA has no Payload/*.app")
        app = app_roots[0]
        info_name = f"Payload/{app}/Info.plist"
        executable = plistlib.loads(archive.read(info_name))["CFBundleExecutable"]
        executable_name = f"Payload/{app}/{executable}"

        removed = []
        with zipfile.ZipFile(destination, "w") as output:
            output.comment = archive.comment
            for entry in archive.infolist():
                basename = PurePosixPath(entry.filename).name.lower()
                if basename in TARGETS:
                    removed.append(entry.filename)
                    continue
                data = archive.read(entry)
                if entry.filename == executable_name:
                    data, commands = strip_load_commands(data)
                    removed.extend(commands)
                output.writestr(entry, data)
    return removed


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("source")
    parser.add_argument("destination")
    args = parser.parse_args()
    removed = clean_ipa(args.source, args.destination)
    print(f"removed {len(removed)} previous Taurus injection entries")
    for item in removed:
        print(f"  {item}")


if __name__ == "__main__":
    main()
