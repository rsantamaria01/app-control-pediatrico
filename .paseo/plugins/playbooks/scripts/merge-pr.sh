#!/usr/bin/env bash
set -euo pipefail
fail() { printf '{"summary":%s}\n' "$(jq -Rn --arg message "$1" '$message')"; exit 1; }
pr=${PLAYBOOK_INPUT_PR_URL:?Missing PR URL}
sha=${PLAYBOOK_INPUT_HEAD_SHA:?Missing approved CI head SHA}
info=$(gh pr view "$pr" --json headRefOid,state,isDraft,baseRefName) || fail 'Cannot inspect PR before merge'
[[ $(jq -r .headRefOid <<< "$info") == "$sha" ]] || fail 'PR head changed after CI passed'
[[ $(jq -r .state <<< "$info") == OPEN ]] || fail 'PR is not open'
base=$(jq -r .baseRefName <<< "$info")
[[ "$base" == feat/alpha || "$base" == main ]] || fail 'Unexpected PR target'
# Drafts require Raul to mark ready after reviewing the preview; no admin bypass.
[[ $(jq -r .isDraft <<< "$info") == false ]] || fail 'Raul must mark the PR ready before merge'
"$(dirname "$0")/wait-ci.sh" || fail 'CI is no longer green for this head'
gh pr merge "$pr" --merge --match-head-commit "$sha" || fail 'GitHub refused merge'
if [[ -n "${PLAYBOOK_INPUT_WORKSPACE_ID:-}" ]]; then
  paseo script stop web --workspace "$PLAYBOOK_INPUT_WORKSPACE_ID" || fail 'Merged, but failed to stop preview'
  paseo workspace archive "$PLAYBOOK_INPUT_WORKSPACE_ID" || fail 'Merged, but failed to archive preview workspace'
fi
printf '%s\n' '{"summary":"PR merged; preview stopped and archived"}'
