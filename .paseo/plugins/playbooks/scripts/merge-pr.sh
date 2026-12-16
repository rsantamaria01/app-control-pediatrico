#!/usr/bin/env bash
set -euo pipefail
fail() { printf '{"summary":%s}\n' "$(jq -Rn --arg message "$1" '$message')"; exit 1; }
pr=${PLAYBOOK_INPUT_PR_URL:?Missing PR URL}
sha=${PLAYBOOK_INPUT_HEAD_SHA:?Missing CI-validated head SHA}
info=$(gh pr view "$pr" --json headRefOid,state,isDraft,baseRefName) || fail 'Cannot inspect PR before merge'
[[ $(jq -r .headRefOid <<< "$info") == "$sha" ]] || fail 'PR head changed after CI passed'
[[ $(jq -r .state <<< "$info") == OPEN ]] || fail 'PR is not open'
base=$(jq -r .baseRefName <<< "$info")
[[ "$base" == feat/alpha || "$base" == main ]] || fail 'Unexpected PR target'
# Runs merge by themselves once GitHub CI is green (decided by Raul 2026-12-16); no admin bypass.
if [[ $(jq -r .isDraft <<< "$info") == true ]]; then gh pr ready "$pr" >/dev/null || fail 'Cannot mark the PR ready'; fi
gh pr merge "$pr" --merge --match-head-commit "$sha" || fail 'GitHub refused merge'
printf '%s\n' '{"summary":"PR merged after green CI"}'
