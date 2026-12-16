#!/usr/bin/env bash
# Starts the run's own workspace `web` service (paseo.json) and returns its tunnel URL for ui_gate.
# Exit 75 = not ready yet. Never edits tracked files.
set -euo pipefail
run_file="/root/.paseo/plugin-data/lerenn/paseo-playbooks/runs/${PLAYBOOK_RUN_ID:?}.json"
ws="$(jq -er .workspaceId "$run_file")"
dir="${PLAYBOOK_WORKSPACE:?}"
state="$(paseo script ls --workspace "$ws" --json)"
lifecycle="$(jq -r '.[] | select(.scriptName == "web") | .lifecycle // empty' <<<"$state")"
if [[ "$lifecycle" != running ]]; then
  [[ -d "$dir/node_modules" ]] || (cd "$dir" && pnpm install --frozen-lockfile) >&2
  paseo script start web --workspace "$ws" >&2
  exit 75
fi
url="$(jq -r '.[] | select(.scriptName == "web" and .health == "healthy" and .tunnel.state == "ready") | .tunnel.url // empty' <<<"$state")"
[[ "$url" =~ ^https://[^[:space:]]+$ ]] || { echo "Waiting for a healthy web service and tunnel in $ws" >&2; exit 75; }
jq -cn --arg url "$url" --arg ws "$ws" '{summary: ("UI preview ready: " + $url), outputs: {preview_url: $url, workspace_id: $ws}}'
