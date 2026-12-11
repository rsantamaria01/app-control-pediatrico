#!/usr/bin/env bash
set -euo pipefail
fail() { printf '{"summary":%s}\n' "$(jq -Rn --arg message "$1" '$message')"; exit 1; }
pr=${PLAYBOOK_INPUT_PR_URL:?Missing PR URL}
info=$(gh pr view "$pr" --json headRefName,headRefOid,state) || fail 'Cannot read PR'
[[ $(jq -r .state <<< "$info") == OPEN ]] || fail 'PR is not open'
branch=$(jq -r .headRefName <<< "$info")
sha=$(jq -r .headRefOid <<< "$info")
[[ $(git rev-parse HEAD) == "$sha" && $(git branch --show-current) == "$branch" ]] || fail 'Preview worktree does not match the PR head'
# The preview workspace owns the single managed web service; do not start another if it is occupied.
[[ -z $(pgrep -fa '[n]uxt dev' | grep -v "^$$ " || true) ]] || fail 'A Nuxt preview already occupies this host'
current=$(paseo script ls --json) || fail 'Cannot inspect managed web service'
state=$(jq -r '.[] | select(.scriptName == "web") | .lifecycle' <<< "$current")
[[ "$state" == stopped || "$state" == exited || "$state" == failed ]] || fail 'A managed web preview already occupies this host'
workspace=$(paseo workspace create --isolation local --path "$PWD" --title "Preview $branch" --json) || fail 'Cannot register preview workspace'
id=$(jq -r '.workspaceId // .id' <<< "$workspace")
[[ -n "$id" && "$id" != null ]] || fail 'Preview workspace ID missing'
started=$(paseo script start web --workspace "$id" --json) || fail 'Cannot start web preview'
url=$(jq -r '.publicProxyUrl // .proxyUrl // .tunnel.url // empty' <<< "$started")
if [[ -z "$url" ]]; then
  info=$(paseo script ls --workspace "$id" --json) || fail 'Cannot inspect preview tunnel'
  url=$(jq -r '.[] | select(.scriptName == "web") | .publicProxyUrl // .proxyUrl // .tunnel.url // empty' <<< "$info")
fi
[[ "$url" == https://* ]] || fail 'Preview tunnel URL is not available yet'
curl --fail --silent --show-error --max-time 10 "$url" -o /dev/null || fail 'Preview is not healthy yet'
printf '{"summary":"Preview healthy","outputs":{"preview_url":"%s","workspace_id":"%s"}}\n' "$url" "$id"
