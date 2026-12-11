#!/usr/bin/env bash
set -euo pipefail
fail() { printf '{"summary":%s}\n' "$(jq -Rn --arg message "$1" '$message')"; exit 1; }
pr=${PLAYBOOK_INPUT_PR_URL:?Missing PR URL}
info=$(gh pr view "$pr" --json headRefName,headRefOid,state) || fail 'Cannot read PR'
[[ $(jq -r .state <<< "$info") == OPEN ]] || fail 'PR is not open'
branch=$(jq -r .headRefName <<< "$info")
sha=$(jq -r .headRefOid <<< "$info")
[[ $(git rev-parse HEAD) == "$sha" ]] || fail 'Preview worktree does not match the PR head'
# The preview workspace owns the single managed web service; do not start another if it is occupied.
# A retry reuses the local workspace and service rather than starting a second preview.
existing=$(paseo workspace ls --json) || fail 'Cannot inspect preview workspaces'
id=$(jq -r --arg path "$PWD" '.[] | select(.cwd == $path) | .workspaceId' <<< "$existing" | head -n 1)
if [[ -z "$id" ]]; then
  [[ -z $(pgrep -fa '[n]uxt dev' | grep -v "^$$ " || true) ]] || fail 'Another Nuxt preview already occupies this host'
  workspace=$(paseo workspace create --isolation local --path "$PWD" --title "Preview $branch" --json) || fail 'Cannot register preview workspace'
  id=$(jq -r '.workspaceId // .id' <<< "$workspace")
fi
[[ -n "$id" && "$id" != null ]] || fail 'Preview workspace ID missing'
info=$(paseo script ls --workspace "$id" --json) || fail 'Cannot inspect managed web service'
state=$(jq -r '.[] | select(.scriptName == "web") | .lifecycle' <<< "$info")
if [[ "$state" != running ]]; then
  [[ -z $(pgrep -fa '[n]uxt dev' | grep -v "^$$ " || true) ]] || fail 'Another Nuxt preview already occupies this host'
  [[ "$state" == stopped || "$state" == exited || "$state" == failed ]] || fail 'A managed web preview already occupies this host'
  paseo script start web --workspace "$id" --json > /dev/null || fail 'Cannot start web preview'
fi
info=$(paseo script ls --workspace "$id" --json) || fail 'Cannot inspect preview tunnel'
url=$(jq -r '.[] | select(.scriptName == "web") | .publicProxyUrl // .proxyUrl // .tunnel.url // empty' <<< "$info")
[[ "$url" == https://* ]] || { echo 'Preview tunnel is starting'; exit 75; }
curl --fail --silent --show-error --max-time 10 "$url" -o /dev/null || { echo 'Preview service is starting'; exit 75; }
printf '{"summary":"Preview healthy","outputs":{"preview_url":"%s","workspace_id":"%s"}}\n' "$url" "$id"
