#!/usr/bin/env python3
"""Write the header with the newest CHANGELOG.md sections the app shows after an update (App/About/WhatsNew.x).

Usage: whats-new.py <CHANGELOG.md> <out.h>

Each section is "## <version> (<date>)" and its lines up to the next one; the newest ten are kept, newest
first, as one JSON string the app parses. The file is only rewritten when it changes, so an unchanged
changelog does not rebuild the app.
"""
import json
import re
import sys
from pathlib import Path

HEAD = re.compile(r"^## \[?(\d+(?:\.\d+)*)\]?(?:\([^)]*\))?\s*(?:\((\d{4}-\d{2}-\d{2})\))?")
KEEP = 10


def sections(text: str) -> list:
    found, current = [], None
    for line in text.splitlines():
        match = HEAD.match(line)
        if match:
            current = {"version": match.group(1), "date": match.group(2) or "", "lines": []}
            found.append(current)
        elif current is not None:
            current["lines"].append(line)
    return [{"version": s["version"], "date": s["date"], "body": "\n".join(s["lines"]).strip()} for s in found[:KEEP]]


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    source = Path(sys.argv[1])
    entries = sections(source.read_text(encoding="utf-8")) if source.exists() else []
    literal = json.dumps(json.dumps(entries, ensure_ascii=False), ensure_ascii=False)
    out = Path(sys.argv[2])
    text = ("// Written by scripts/whats-new.py from CHANGELOG.md at build time; not checked in.\n"
            f"#define SG_WHATS_NEW_JSON @{literal}\n")
    if not out.exists() or out.read_text(encoding="utf-8") != text:
        out.write_text(text, encoding="utf-8")


if __name__ == "__main__":
    main()
