#!/bin/bash
# Takes a picture of the harness in each of its states, in build/pictures. Boots a simulator of its own choosing: the
# newest iOS there is and a middling iPhone.
set -euo pipefail
cd "$(dirname "$0")"
DEVICE=$(xcrun simctl list devices available --json | python3 -c '
import json, sys
found = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if ".iOS-" not in runtime: continue
    version = tuple(int(n) for n in runtime.split(".iOS-")[1].split("-"))
    for d in devices:
        if d["name"].startswith("iPhone"):
            found.append((version, d["name"].replace("iPhone ", "").isdigit(), d["name"], d["udid"]))
best = max(found)
print(best[3]); print(best[2], best[0], file=sys.stderr)')
xcrun simctl boot "$DEVICE" || true
xcrun simctl bootstatus "$DEVICE" -b
xcrun simctl install "$DEVICE" build/TaurusAIHarness.app
mkdir -p build/pictures
shot() {   # name, seconds, arguments...
  local name=$1 wait=$2; shift 2
  xcrun simctl launch --terminate-running-process "$DEVICE" com.taurus.aiharness "$@"
  sleep "$wait"
  xcrun simctl io "$DEVICE" screenshot --type=png "build/pictures/$name.png"
}
shot 0-warm 6 de
shot 1-empty 3 de
shot 2-songs 4 de "say=hardtekk"
shot 3-more 6 de "say=hardtekk" "say=nur deutsche"
shot 4-step 3 de slow "say=white girl music"
shot 5-key 5 de "say=hardtekk" "type=mehr da"
shot 6-all 6 de "say=hardtekk" all "scroll=500"
shot 7-english 4 en "say=what can you do"
shot 8-offline 4 de offline "say=white girl music"
shot 9-settings 4 de settings
