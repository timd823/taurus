import importlib.util
import plistlib
import struct
import tempfile
import unittest
import zipfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("strip_injected", ROOT / "scripts/strip-injected-dylibs.py")
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


def command(kind, name):
    encoded = name.encode() + b"\0"
    size = (24 + len(encoded) + 7) & ~7
    return struct.pack("<6I", kind, size, 24, 0, 0, 0) + encoded + b"\0" * (size - 24 - len(encoded))


def macho(commands):
    table = b"".join(commands)
    header = struct.pack("<8I", 0xFEEDFACF, 0x0100000C, 0, 2, len(commands), len(table), 0, 0)
    return header + table + b"payload"


class StripInjectedDylibsTests(unittest.TestCase):
    def test_removes_old_files_and_all_matching_load_commands(self):
        old = command(0x80000018, "@rpath/spotifyglass.dylib")
        groups = command(0x80000018, "@rpath/SpotifyGlassAppGroups.dylib")
        system = command(0xC, "/usr/lib/libSystem.B.dylib")
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "source.ipa"
            output = Path(directory) / "output.ipa"
            with zipfile.ZipFile(source, "w") as archive:
                archive.writestr("Payload/Spotify.app/Info.plist", plistlib.dumps({"CFBundleExecutable": "Spotify"}))
                archive.writestr("Payload/Spotify.app/Spotify", macho([old, system, old, groups]))
                archive.writestr("Payload/Spotify.app/Frameworks/spotifyglass.dylib", b"old")
                archive.writestr("Payload/Spotify.app/Frameworks/SpotifyGlassAppGroups.dylib", b"old")

            removed = MODULE.clean_ipa(str(source), str(output))
            self.assertEqual(len(removed), 5)
            with zipfile.ZipFile(output) as archive:
                names = archive.namelist()
                self.assertFalse(any(Path(name).name.lower() in MODULE.TARGETS for name in names))
                binary = archive.read("Payload/Spotify.app/Spotify")
            ncmds, sizeofcmds = struct.unpack_from("<II", binary, 16)
            self.assertEqual(ncmds, 1)
            self.assertEqual(sizeofcmds, len(system))
            self.assertEqual(binary[32 : 32 + len(system)], system)


if __name__ == "__main__":
    unittest.main()
