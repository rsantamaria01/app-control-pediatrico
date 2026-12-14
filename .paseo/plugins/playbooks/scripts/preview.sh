#!/usr/bin/env bash
set -euo pipefail
fail() { printf '{"summary":%s}\n' "$(jq -Rn --arg message "$1" '$message')"; exit 1; }
pr=${PLAYBOOK_INPUT_PR_URL:?Missing PR URL}
sha=${PLAYBOOK_INPUT_HEAD_SHA:?Missing CI-approved head SHA}
info=$(gh pr view "$pr" --json headRefName,headRefOid,state) || fail 'Cannot read PR'
[[ $(jq -r .state <<< "$info") == OPEN ]] || fail 'PR is not open'
[[ $(jq -r .headRefOid <<< "$info") == "$sha" ]] || fail 'PR head changed after CI passed'
branch=$(jq -r .headRefName <<< "$info")
existing=$(paseo workspace ls --json) || fail 'Cannot inspect preview workspaces'
workspace=$(jq -c --arg name "Preview $branch" '[.[] | select(.name == $name and .isolation == "worktree")] | first // empty' <<< "$existing")
if [[ -z "$workspace" ]]; then
  git fetch origin "$branch" || fail 'Cannot fetch PR branch'
  workspace=$(paseo workspace create --isolation worktree --mode checkout-branch --branch "$branch" --path /root/projects/app-control-pediatrico --title "Preview $branch" --json) || fail 'Cannot create preview workspace'
fi
id=$(jq -r '.workspaceId // .id // empty' <<< "$workspace")
cwd=$(jq -r '.cwd // empty' <<< "$workspace")
[[ -n "$id" && -d "$cwd" ]] || fail 'Preview workspace ID or directory missing'
info=$(paseo script ls --workspace "$id" --json) || fail 'Cannot inspect managed web service'
state=$(jq -r '.[] | select(.scriptName == "web") | .lifecycle' <<< "$info")
if [[ $(git -C "$cwd" rev-parse HEAD) != "$sha" ]]; then
  [[ -z $(git -C "$cwd" status --porcelain --untracked-files=no) ]] || fail 'Preview checkout has tracked changes'
  if [[ "$state" == running ]]; then
    paseo script stop web --workspace "$id" || fail 'Cannot stop old preview'
    state=stopped
  fi
  git -C "$cwd" fetch origin "$branch" || fail 'Cannot fetch PR head in preview'
  git -C "$cwd" cat-file -e "$sha^{commit}" || fail 'CI-approved commit is not available in preview'
  git -C "$cwd" switch --detach "$sha" || fail 'Cannot move preview to CI-approved head'
fi
[[ $(git -C "$cwd" rev-parse HEAD) == "$sha" ]] || fail 'Preview checkout does not match CI-approved head'
if [[ "$state" != running ]]; then
  [[ "$state" == stopped || "$state" == exited || "$state" == failed ]] || fail 'Preview service is not stopped'
  (cd "$cwd" && pnpm install --frozen-lockfile) || fail 'Cannot install preview dependencies'
  paseo script start web --workspace "$id" --json > /dev/null || fail 'Cannot start web preview'
fi
info=$(paseo script ls --workspace "$id" --json) || fail 'Cannot inspect preview tunnel'
url=$(jq -r '.[] | select(.scriptName == "web") | .publicProxyUrl // .proxyUrl // .tunnel.url // empty' <<< "$info")
[[ "$url" == https://* ]] || { echo 'Preview tunnel is starting'; exit 75; }
curl --fail --silent --show-error --max-time 10 "$url" -o /dev/null || { echo 'Preview service is starting'; exit 75; }
printf '{"summary":"Preview healthy","outputs":{"preview_url":"%s","workspace_id":"%s"}}\n' "$url" "$id"
