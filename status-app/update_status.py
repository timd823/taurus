#!/usr/bin/env python3
"""Mark a feature in Resources/status.json and recompute the percentage.

    update_status.py "<title>" done|todo|ios-only ["note"] [--log "text"]

The percentage counts only features Android can have: done / (done + todo).
"""
import datetime
import json
import os
import re
import sys

PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "Resources", "status.json")


def main(argv):
    log = None
    if "--log" in argv:
        i = argv.index("--log")
        log = argv[i + 1]
        argv = argv[:i] + argv[i + 2:]
    status = json.load(open(PATH, encoding="utf-8"))
    if argv:
        title, state = argv[0], argv[1]
        if state not in ("done", "todo", "ios-only"):
            sys.exit("state must be done, todo or ios-only")
        hits = [m for m in status["milestones"] if m["title"] == title]
        if len(hits) != 1:
            sys.exit("no single feature titled %r" % title)
        hits[0]["state"] = state
        hits[0]["done"] = state == "done"
        if len(argv) > 2:
            hits[0]["note"] = argv[2] or None
    ms = status["milestones"]
    done = sum(1 for m in ms if m.get("state") == "done")
    todo = sum(1 for m in ms if m.get("state") == "todo")
    status["overallPercent"] = round(100 * done / (done + todo)) if done + todo else 100
    today = datetime.date.today().isoformat()
    status["updated"] = today
    status["summary"] = re.sub(r"\d+ von \d+ auf Android", "%d von %d auf Android" % (done, done + todo),
                               status["summary"])
    if log:
        status["log"].insert(0, {"date": today, "text": log})
    with open(PATH, "w", encoding="utf-8") as f:
        json.dump(status, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print("%d%% (%d of %d)" % (status["overallPercent"], done, done + todo))


if __name__ == "__main__":
    main(sys.argv[1:])
