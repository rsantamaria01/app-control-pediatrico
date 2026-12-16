#!/usr/bin/env bash
# Tags the merged release commit on main as v<version> and publishes a GitHub release.
set -euo pipefail
version="${PLAYBOOK_INPUT_VERSION:?}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo '{"summary":"Release version must be semantic"}'; exit 1; }
sha="$(gh pr view "${PLAYBOOK_INPUT_PR_URL:?}" --json mergeCommit --jq '.mergeCommit.oid // empty')"
[ -n "$sha" ] || exit 75
gh release view "v$version" >/dev/null 2>&1 || gh release create "v$version" --target "$sha" --title "v$version" --generate-notes >&2
jq -cn --arg s "Released v$version at $sha" '{summary: $s}'
