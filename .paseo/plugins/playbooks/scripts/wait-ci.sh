#!/usr/bin/env bash
set -euo pipefail
fail() { printf '{"summary":%s}\n' "$(jq -Rn --arg message "$1" '$message')"; exit 1; }
pr=${PLAYBOOK_INPUT_PR_URL:?Missing PR URL}
info=$(gh pr view "$pr" --json headRefOid,baseRefName,state) || fail 'Cannot read PR'
sha=$(jq -r .headRefOid <<< "$info")
[[ $(jq -r .state <<< "$info") == OPEN ]] || fail 'PR is not open'
runs=$(gh run list --commit "$sha" --limit 50 --json databaseId,status,conclusion,event) || fail 'Cannot read CI runs'
# Push and pull_request both trigger jobs; require a complete pull_request run for this SHA.
ids=$(jq -r '.[] | select(.event == "pull_request") | .databaseId' <<< "$runs")
[[ -n "$ids" ]] || { echo 'No CI run for this PR head yet'; exit 75; }
required='["ci","ops-smoke","docker-integration","alpha-production-checkpoint"]'
while IFS= read -r id; do
  run=$(jq --argjson id "$id" '.[] | select(.databaseId == $id)' <<< "$runs")
  [[ $(jq -r .status <<< "$run") == completed ]] || { echo "CI run $id still active"; exit 75; }
  [[ $(jq -r .conclusion <<< "$run") == success ]] || fail "$(bash "$(dirname "$0")/ci-failure.sh" "$(jq -r .baseRefName <<< "$info")" "$id")"
  jobs=$(gh run view "$id" --json jobs) || fail "Cannot inspect CI jobs in $id"
  jq -e --argjson required "$required" '([.jobs[] | select(.conclusion == "success") | .name | sub(" \\(.*$"; "")] | unique) as $passed | all($required[]; . as $job | $passed | index($job) != null)' <<< "$jobs" > /dev/null || fail "Required CI jobs did not all pass. $(bash "$(dirname "$0")/ci-failure.sh" "$(jq -r .baseRefName <<< "$info")" "$id")"
done <<< "$ids"
printf '{"summary":"All required GitHub CI jobs passed","outputs":{"head_sha":"%s"}}\n' "$sha"
