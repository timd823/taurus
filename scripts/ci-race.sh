#!/usr/bin/env bash
# CI only (.github/workflows/build-spotify-9.2.2.yml): the IPA is built on two runners at once, and the
# first to publish wins. Sets SKIP=true for the rest of this job when the other job of this run has
# already published, so the slower one neither builds nor uploads a second copy.
set -euo pipefail
JOBS="$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID/attempts/${GITHUB_RUN_ATTEMPT:-1}/jobs" 2>/dev/null || echo '{}')"
DONE="$(printf '%s' "$JOBS" | python3 -c '
import json, os, sys
me = os.environ.get("RUNNER_NAME", "")
data = json.load(sys.stdin)
for job in data.get("jobs", []):
    if job.get("runner_name") == me:
        continue
    for step in job.get("steps") or []:
        if step.get("name") == "Publish prerelease" and step.get("conclusion") == "success":
            print(job.get("name"))
            sys.exit(0)
')"
if [ -n "$DONE" ]; then
  echo "$DONE has published this build already: stopping here."
  echo "SKIP=true" >> "$GITHUB_ENV"
else
  echo "Nothing published yet: carrying on."
fi
