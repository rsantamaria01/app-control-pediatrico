#!/usr/bin/env bash
set -euo pipefail
scripts="$(cd "$(dirname "$0")/.." && pwd)/.paseo/plugins/playbooks/scripts"
root=$(mktemp -d /root/scratch/playbook-scripts.XXXXXX)
trap 'rm -rf "$root"' EXIT
mkdir -p "$root/bin"
cat > "$root/bin/pnpm" <<'SH'
#!/usr/bin/env bash
if [[ "$1" == lint && "${FAIL_LINT:-}" == 1 ]]; then exit 1; fi
exit 0
SH
cat > "$root/bin/git" <<'SH'
#!/usr/bin/env bash
case "$1" in fetch|merge-base) exit 0 ;; diff) echo test/unit/sample.test.ts ;; rev-parse) echo abcdef ;; branch) echo "${FAKE_BRANCH:-wrong/test}" ;; esac
SH
cat > "$root/bin/paseo" <<'SH'
#!/usr/bin/env bash
if [[ "$1 $2" == 'workspace ls' ]]; then printf '%s\n' "${FAKE_WORKSPACES:-[]}";
elif [[ "$1 $2" == 'script ls' ]]; then printf '%s\n' "${FAKE_SCRIPTS:-[]}";
elif [[ "$1 $2" == 'workspace create' || "$1 $2" == 'script start' ]]; then echo 'must not create a second preview' >&2; exit 1; fi
SH
cat > "$root/bin/gh" <<'SH'
#!/usr/bin/env bash
if [[ "$1 $2" == 'pr view' ]]; then
  if [[ "$*" == *'--jq .url'* ]]; then exit 1; fi
  if [[ "$*" == *'--jq .baseRefName'* ]]; then echo feat/alpha; else printf '%s\n' '{"headRefName":"chore/test","headRefOid":"abcdef","baseRefName":"feat/alpha","state":"OPEN"}'; fi
elif [[ "$1 $2" == 'pr create' ]]; then
  printf '%s\n' 'https://github.com/example/test/pull/1'
elif [[ "$1 $2" == 'run list' ]]; then
  printf '%s\n' "${FAKE_RUNS:-[]}"
elif [[ "$1 $2" == 'run view' ]]; then
  printf '%s\n' "$FAKE_JOBS"
fi
SH
chmod +x "$root/bin"/*
export PATH="$root/bin:$PATH"
export PLAYBOOK_INPUT_TARGET_BRANCH=feat/alpha PLAYBOOK_INPUT_PR_URL=https://github.com/example/test/pull/1
export PLAYBOOK_INPUT_HEAD_SHA=abcdef
export FAIL_LINT=1
if (cd "$root" && "$scripts/checks.sh") > "$root/checks.out" 2>&1; then echo 'checks accepted broken lint' >&2; exit 1; fi
[[ $(tail -n 1 "$root/checks.out" | jq -r .summary) == *lint* ]]
unset FAIL_LINT
export FAKE_RUNS='[]'
if (cd "$root" && "$scripts/wait-ci.sh") > "$root/ci.out" 2>&1; then echo 'CI passed without runs' >&2; exit 1; else [[ $? == 75 ]]; fi
export FAKE_RUNS='[{"databaseId":12,"status":"completed","conclusion":"success","event":"pull_request"}]'
export FAKE_JOBS='{"jobs":[{"name":"ci","conclusion":"success"},{"name":"ops-smoke","conclusion":"failure"},{"name":"docker-integration","conclusion":"success"},{"name":"alpha-production-checkpoint","conclusion":"success"}]}'
if (cd "$root" && "$scripts/wait-ci.sh") > "$root/ci.out" 2>&1; then echo 'CI accepted failed job' >&2; exit 1; fi
export FAKE_JOBS='{"jobs":[{"name":"ci (ubuntu-latest, 24)","conclusion":"success"},{"name":"ops-smoke","conclusion":"success"},{"name":"docker-integration","conclusion":"success"},{"name":"alpha-production-checkpoint","conclusion":"success"}]}'
(cd "$root" && "$scripts/wait-ci.sh") > "$root/ci.out" 2>&1 || { cat "$root/ci.out"; exit 1; }
[[ $(tail -n 1 "$root/ci.out" | jq -r .outputs.head_sha) == abcdef ]]
export PLAYBOOK_INPUT_BRANCH_PREFIX=chore
if (cd "$root" && "$scripts/open-pr.sh") > "$root/pr.out" 2>&1; then echo 'accepted wrong branch name' >&2; exit 1; fi
export FAKE_BRANCH=chore/test FAKE_WORKSPACES='[{"workspaceId":"other","cwd":"/another/worktree"}]' FAKE_SCRIPTS='[{"scriptName":"web","lifecycle":"running"}]'
if (cd "$root" && "$scripts/preview.sh") > "$root/preview.out" 2>&1; then echo 'accepted occupied preview' >&2; exit 1; fi
[[ $(tail -n 1 "$root/preview.out" | jq -r .summary) == *preview* ]]
printf '%s\n' 'playbook scripts guard tests passed'
