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
DATA=$(xcrun simctl get_app_container "$DEVICE" com.taurus.aiharness data)
xcrun simctl spawn "$DEVICE" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true || true
shot() {   # name, arguments... ; the app says when it is ready, as a simulator can take its time to start it
  local name=$1; shift
  rm -f "$DATA/Documents/ready"
  xcrun simctl launch --terminate-running-process "$DEVICE" com.taurus.aiharness "$@"
  for _ in $(seq 1 120); do [ -f "$DATA/Documents/ready" ] && break; sleep 0.5; done
  [ -f "$DATA/Documents/ready" ] || echo "::warning::$name never got ready"
  xcrun simctl io "$DEVICE" screenshot --type=png "build/pictures/$name.png"
}
# What a tap or a message tells the player, against what it should.
told() {   # name, what is expected, arguments...
  local name=$1 want=$2; shift 2
  rm -f "$DATA/Documents/told"
  shot "$name" "$@"
  local got; got=$(cat "$DATA/Documents/told" 2>/dev/null || true)
  if [ "$got" = "$want" ]; then echo "ok $name: $got"; else echo "::error::$name told the player '$got' instead of '$want'"; FAILED=1; fi
}
FAILED=
told 15-play "deed 1, 20 songs from 0" de "say=hardtekk" "press=Play"
told 16-song "deed 1, 20 songs from 2" de "say=hardtekk" "song=2"
told 17-timer "control 11, 30 minutes" de "say=Sleep-Timer" "chip=1"
shot 18-talk de "say=Wie geht's dir?" "say=nächster Song"
shot 1-empty de
shot 2-songs de "say=hardtekk"
shot 3-more de "say=hardtekk" "say=nur deutsche"
shot 4-step de slow "say=white girl music"
shot 5-key de "say=hardtekk" "type=mehr da"
shot 6-all de "say=hardtekk" all "scroll=500"
shot 7-english en "say=what can you do"
shot 8-offline de offline "say=white girl music"
shot 9-settings de settings
shot 10-change de "say=Kannst du auch Einstellungen ändern?" "say=Werbung aus"
shot 11-accounts de settings row=2
shot 12-signed-out de settings row=2 row=0
shot 13-signed-in de signedin settings row=2 row=3
shot 14-models de signedin settings row=2 row=3 row=0
[ -z "$FAILED" ]
