#!/usr/bin/env bash
set -euo pipefail
fail() { printf '{"summary":%s}\n' "$(jq -Rn --arg message "$1" '$message')"; exit 1; }
base=${PLAYBOOK_INPUT_TARGET_BRANCH:-feat/alpha}
prefix=${PLAYBOOK_INPUT_BRANCH_PREFIX:-}
version=${PLAYBOOK_INPUT_RELEASE_VERSION:-}
case "$base:$prefix" in feat/alpha:feature|feat/alpha:bugfix|feat/alpha:chore|main:) ;; *) fail 'Invalid target branch or branch prefix' ;; esac
branch=$(git branch --show-current)
if [[ "$base" == main ]]; then
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$branch" == "release/v$version" ]] || fail 'Release branch must be release/v<version>'
else
  [[ "$branch" == "$prefix/"* ]] || fail "Branch must start with $prefix/"
fi
[[ -z $(git status --porcelain) ]] || fail 'Commit all changes before opening a PR'
git fetch origin "$base" || fail 'Cannot fetch target branch'
git merge-base --is-ancestor "origin/$base" HEAD || fail "Branch is behind origin/$base; rebase and rerun checks"
git push -u origin "$branch" || fail 'Push failed'
pr=$(gh pr view "$branch" --json url,baseRefName --jq .url 2>/dev/null || true)
if [[ -z "$pr" ]]; then
  pr=$(gh pr create --draft --base "$base" --head "$branch" --title "$(git log -1 --pretty=%s)" --body "Playbook run ${PLAYBOOK_RUN_ID:-unknown}. Review and merge only after CI and Raul's approval.") || fail 'Could not create draft PR'
fi
actual=$(gh pr view "$pr" --json baseRefName --jq .baseRefName) || fail 'Cannot verify PR base'
[[ "$actual" == "$base" ]] || fail "PR targets $actual instead of $base"
printf '{"summary":"Draft PR open","outputs":{"pr_url":"%s"}}\n' "$pr"
