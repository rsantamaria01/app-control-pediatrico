#!/usr/bin/env bash
set -euo pipefail
fail() { printf '{"summary":%s}\n' "$(jq -Rn --arg message "$1" '$message')"; exit 1; }
base=${PLAYBOOK_INPUT_TARGET_BRANCH:-feat/alpha}
prefix=${PLAYBOOK_INPUT_BRANCH_PREFIX:-}
version=${PLAYBOOK_INPUT_RELEASE_VERSION:-}
case "$base:$prefix" in feat/alpha:feature|feat/alpha:bugfix|feat/alpha:chore|main:) ;; *) fail 'Invalid target branch or branch prefix' ;; esac
source_branch=$(git branch --show-current)
if [[ "$base" == main ]]; then
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail 'Release version must be semantic'
  branch="release/v$version"
else
  [[ "$source_branch" == playbooks/* && -n "${PLAYBOOK_RUN_ID:-}" ]] || fail 'Expected an isolated Paseo run'
  branch="$prefix/${PLAYBOOK_RUN_ID//[^a-zA-Z0-9-]/-}"
fi
if git status --porcelain --untracked-files=all | grep -qvFx '?? .nuxtrc'; then
  fail 'Commit changes before opening a PR (only generated .nuxtrc may remain untracked)'
fi
git fetch origin "$base" || fail 'Cannot fetch target branch'
git merge-base --is-ancestor "origin/$base" HEAD || fail "Branch is behind origin/$base; rebase and rerun checks"
git push -u origin "HEAD:refs/heads/$branch" || fail 'Push failed'
pr=$(gh pr view "$branch" --json url,baseRefName --jq .url 2>/dev/null || true)
if [[ -z "$pr" ]]; then
  pr=$(gh pr create --draft --base "$base" --head "$branch" --title "$(git log -1 --pretty=%s)" --body "$(cat <<EOF
Playbook run ${PLAYBOOK_RUN_ID:-unknown}. Merges automatically once GitHub CI passes on this head; UI changes passed Raul's ui_gate first.

Changes against ${base}:
$(git log --format='- %B' "origin/$base..HEAD")
EOF
)") || fail 'Could not create draft PR'
fi
actual=$(gh pr view "$pr" --json baseRefName --jq .baseRefName) || fail 'Cannot verify PR base'
[[ "$actual" == "$base" ]] || fail "PR targets $actual instead of $base"
printf '{"summary":"Draft PR open","outputs":{"pr_url":"%s"}}\n' "$pr"
