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
[[ -z $(git status --porcelain) ]] || fail 'Commit all changes before opening a PR'
git fetch origin "$base" || fail 'Cannot fetch target branch'
git merge-base --is-ancestor "origin/$base" HEAD || fail "Branch is behind origin/$base; rebase and rerun checks"
git push -u origin "HEAD:refs/heads/$branch" || fail 'Push failed'
pr=$(gh pr view "$branch" --json url,baseRefName --jq .url 2>/dev/null || true)
if [[ -z "$pr" ]]; then
  pr=$(gh pr create --draft --base "$base" --head "$branch" --title "$(git log -1 --pretty=%s)" --body "$(cat <<EOF
Playbook run ${PLAYBOOK_RUN_ID:-unknown}. Review and merge only after CI and Raul's approval.

Playbook standard (chore scope):
1. Merge rejection returns to build; release hold still ends — .paseo/plugins/playbooks/change.yaml, release.yaml (unchanged).
2. Plan rejection retries five times — .paseo/plugins/playbooks/feature.yaml.
3. Isolated, CI-pinned preview and run-end cleanup — .paseo/plugins/playbooks/scripts/preview.sh, merge-pr.sh, cleanup-preview.sh, change.yaml, feature.yaml, bugfix.yaml, chore.yaml, paseo.json.
4. Node 24 and packageManager pnpm parity, fresh base diff and commit-specific CI — .paseo/plugins/playbooks/scripts/checks.sh, wait-ci.sh (unchanged).
5. Preserve defaults and Sidekick — .paseo/plugins/playbooks/defaults/main.yaml and sidekick/ (unchanged).
6. Document the rules — AGENTS.md.
EOF
)") || fail 'Could not create draft PR'
fi
actual=$(gh pr view "$pr" --json baseRefName --jq .baseRefName) || fail 'Cannot verify PR base'
[[ "$actual" == "$base" ]] || fail "PR targets $actual instead of $base"
printf '{"summary":"Draft PR open","outputs":{"pr_url":"%s"}}\n' "$pr"
