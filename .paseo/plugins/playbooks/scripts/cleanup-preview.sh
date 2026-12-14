#!/usr/bin/env bash
set -euo pipefail
record=$(git rev-parse --git-path paseo-preview.json)
run=${PLAYBOOK_RUN_ID:?Missing playbook run ID}
slug="preview-${run//[^a-zA-Z0-9-]/-}"
source_repo=$(realpath "$(git rev-parse --git-common-dir)")
[[ "$source_repo" == "$(realpath /root/projects/app-control-pediatrico/.git)" ]] || { echo 'Preview owner is not the app repository' >&2; exit 1; }
# The run's gitdir holds the ID; the unique slug recovers a create interrupted before recording it.
[[ -f "$record" ]] || { printf '%s\n' '{"summary":"No preview workspace to clean up"}'; exit 0; }
workspaces=$(paseo workspace ls --background --json)
saved=$(cat "$record")
branch=$(jq -r '.branch // empty' <<< "$saved")
id=$(jq -r '.id // empty' <<< "$saved")
if [[ -z "$id" ]]; then
  id=$(jq -r --arg slug "$slug" '[.[] | select((.cwd | split("/") | last) == $slug and .isolation == "worktree")] | first | .workspaceId // empty' <<< "$workspaces")
fi
cwd=$(jq -r --arg id "$id" '.[] | select(.workspaceId == $id) | .cwd' <<< "$workspaces")
[[ -n "$id" ]] || { printf '%s\n' '{"summary":"No preview workspace to clean up"}'; exit 0; }
[[ -z "${PLAYBOOK_INPUT_WORKSPACE_ID:-}" || "$id" == "$PLAYBOOK_INPUT_WORKSPACE_ID" ]] || { echo 'Preview workspace ID mismatch' >&2; exit 1; }
workspace=$(jq -c --arg id "$id" '[.[] | select(.workspaceId == $id)] | first // empty' <<< "$workspaces")
if [[ -z "$workspace" ]]; then
  rm -f -- "$record"
  printf '%s\n' '{"summary":"Preview workspace already archived"}'
  exit 0
fi
[[ "$cwd" == "$(jq -r '.cwd // empty' <<< "$saved")" || -z "$(jq -r '.cwd // empty' <<< "$saved")" ]] || { echo 'Preview workspace directory mismatch' >&2; exit 1; }
[[ $(jq -r .cwd <<< "$workspace") == "$cwd" && $(jq -r .isolation <<< "$workspace") == worktree && "${cwd##*/}" == "$slug" && -n "$branch" ]] || { echo 'Preview workspace identity mismatch' >&2; exit 1; }
[[ $(realpath "$(git -C "$cwd" rev-parse --git-common-dir)") == "$source_repo" ]] || { echo 'Preview repository mismatch' >&2; exit 1; }
head=$(git -C "$cwd" rev-parse HEAD)
current_branch=$(git -C "$cwd" symbolic-ref -q --short HEAD || true)
[[ "$current_branch" == "$branch" || ( "$head" == "$(jq -r '.sha // empty' <<< "$saved")" && -z "$current_branch" ) ]] || { echo 'Preview branch or pinned commit mismatch' >&2; exit 1; }
paseo script stop web --workspace "$id"
# Nuxt generates this untracked local setting; never remove a tracked or symlinked file.
if [[ -f "$cwd/.nuxtrc" && ! -L "$cwd/.nuxtrc" ]] && [[ $(git -C "$cwd" ls-files --others --exclude-standard -- .nuxtrc) == .nuxtrc ]]; then
  rm -- "$cwd/.nuxtrc"
fi
if [[ -f "$cwd/node_modules/.modules.yaml" && ! -L "$cwd/node_modules" ]] && git -C "$cwd" check-ignore -q -- node_modules && [[ -z $(git -C "$cwd" ls-files -- node_modules) ]]; then
  rm -rf -- "$cwd/node_modules"
fi
paseo workspace archive "$id"
remaining=$(paseo workspace ls --background --json)
[[ -z $(jq -r --arg id "$id" '.[] | select(.workspaceId == $id) | .workspaceId' <<< "$remaining") ]] || { echo 'Preview workspace remains active after archive' >&2; exit 1; }
rm -f -- "$record"
printf '%s\n' '{"summary":"Preview stopped and archived"}'
