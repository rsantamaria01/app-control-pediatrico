#!/usr/bin/env bash
set -euo pipefail
fail() { printf '{"summary":%s}\n' "$(jq -Rn --arg message "$1" '$message')"; exit 1; }
pr=${PLAYBOOK_INPUT_PR_URL:?Missing PR URL}
sha=${PLAYBOOK_INPUT_HEAD_SHA:?Missing CI-approved head SHA}
run=${PLAYBOOK_RUN_ID:?Missing playbook run ID}
info=$(gh pr view "$pr" --json headRefName,headRefOid,state) || fail 'Cannot read PR'
[[ $(jq -r .state <<< "$info") == OPEN ]] || fail 'PR is not open'
[[ $(jq -r .headRefOid <<< "$info") == "$sha" ]] || fail 'PR head changed after CI passed'
branch=$(jq -r .headRefName <<< "$info")
slug="preview-${run//[^a-zA-Z0-9-]/-}"
record=$(git rev-parse --git-path paseo-preview.json)
source_repo=$(realpath "$(git rev-parse --git-common-dir)")
[[ "$source_repo" == "$(realpath /root/projects/app-control-pediatrico/.git)" ]] || fail 'Preview owner is not the app repository'
existing=$(paseo workspace ls --background --json) || fail 'Cannot inspect preview workspaces'
if [[ -f "$record" ]]; then
  saved=$(cat "$record")
  [[ $(jq -r '.branch // empty' <<< "$saved") == "$branch" ]] || fail 'Recorded preview belongs to another branch'
  id=$(jq -r '.id // empty' <<< "$saved")
else
  id=
  jq -n --arg branch "$branch" '{branch:$branch}' > "$record"
fi
# The record exists before creation so after-task cleanup can recover an interrupted startup.
trap 'status=$?; if (( status != 0 && status != 75 )); then "$(dirname "$0")/cleanup-preview.sh" >&2 || true; fi' EXIT
if [[ -z "$id" ]]; then
  workspace=$(jq -c --arg slug "$slug" '[.[] | select((.cwd | split("/") | last) == $slug and .isolation == "worktree")] | first // empty' <<< "$existing")
else
  workspace=$(jq -c --arg id "$id" '[.[] | select(.workspaceId == $id)] | first // empty' <<< "$existing")
fi
if [[ -z "$workspace" ]]; then
  [[ -z "$id" ]] || fail 'Recorded preview workspace ID is no longer active'
  git fetch origin "$branch" || fail 'Cannot fetch PR branch'
  workspace=$(paseo workspace create --isolation worktree --mode checkout-branch --branch "$branch" --path /root/projects/app-control-pediatrico --worktree-slug "$slug" --title "Preview $branch" --json) || fail 'Cannot create preview workspace'
  created_id=$(jq -r '.workspaceId // .id // empty' <<< "$workspace")
  [[ -n "$created_id" ]] || fail 'Created preview workspace ID missing'
  jq -n --arg id "$created_id" --arg branch "$branch" --arg cwd "$(jq -r .cwd <<< "$workspace")" '{id:$id,branch:$branch,cwd:$cwd}' > "$record"
fi
id=$(jq -r '.workspaceId // .id // empty' <<< "$workspace")
cwd=$(jq -r '.cwd // empty' <<< "$workspace")
[[ -n "$id" && -d "$cwd" && "${cwd##*/}" == "$slug" && $(jq -r .isolation <<< "$workspace") == worktree ]] || fail 'Preview workspace identity mismatch'
recorded_id=$(jq -r '.id // empty' < "$record")
[[ -z "$recorded_id" || "$id" == "$recorded_id" ]] || fail 'Recorded preview workspace ID is no longer active'
recorded_cwd=$(jq -r '.cwd // empty' < "$record")
[[ -z "$recorded_cwd" || "$cwd" == "$recorded_cwd" ]] || fail 'Recorded preview workspace directory changed'
[[ $(realpath "$(git -C "$cwd" rev-parse --git-common-dir)") == "$source_repo" ]] || fail 'Preview repository mismatch'
head=$(git -C "$cwd" rev-parse HEAD)
current_branch=$(git -C "$cwd" symbolic-ref -q --short HEAD || true)
[[ "$current_branch" == "$branch" || ( -z "$current_branch" && "$head" == "$(jq -r '.sha // empty' < "$record")" ) ]] || fail 'Preview branch or pinned commit mismatch'
jq -n --arg id "$id" --arg branch "$branch" --arg sha "$head" --arg cwd "$cwd" '{id:$id,branch:$branch,sha:$sha,cwd:$cwd}' > "$record"
info=$(paseo script ls --workspace "$id" --json) || fail 'Cannot inspect managed web service'
state=$(jq -r '.[] | select(.scriptName == "web") | .lifecycle' <<< "$info")
if [[ "$head" != "$sha" ]]; then
  [[ -z "$current_branch" || "$current_branch" == "$branch" ]] || fail 'Preview branch changed'
  [[ -z $(git -C "$cwd" status --porcelain --untracked-files=no) ]] || fail 'Preview checkout has tracked changes'
  if [[ "$state" == running ]]; then
    paseo script stop web --workspace "$id" || fail 'Cannot stop old preview'
    state=stopped
  fi
  git -C "$cwd" fetch origin "$branch" || fail 'Cannot fetch PR head in preview'
  git -C "$cwd" cat-file -e "$sha^{commit}" || fail 'CI-approved commit is not available in preview'
  git -C "$cwd" switch --detach "$sha" || fail 'Cannot move preview to CI-approved head'
  jq -n --arg id "$id" --arg branch "$branch" --arg sha "$sha" --arg cwd "$cwd" '{id:$id,branch:$branch,sha:$sha,cwd:$cwd}' > "$record"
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
