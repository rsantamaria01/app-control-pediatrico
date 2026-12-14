#!/usr/bin/env bash
set -euo pipefail
scripts="$(cd "$(dirname "$0")/.." && pwd)/.paseo/plugins/playbooks/scripts"
root=$(mktemp -d /root/scratch/playbook-scripts.XXXXXX)
trap 'rm -rf -- "$root"' EXIT
mkdir -p "$root/bin" "$root/preview-test"
export TEST_ROOT="$root" TEST_CWD="$root/preview-test"
printf '%s\n' stopped > "$root/state"
printf '%s\n' present > "$root/workspace"
cat > "$root/bin/pnpm" <<'SH'
#!/usr/bin/env bash
case "$1" in
  --version) echo 12.15.0 ;;
  lint) [[ "${FAIL_LINT:-}" != 1 ]] ;;
  install) touch "$TEST_CWD/.nuxtrc"; mkdir -p "$TEST_CWD/node_modules"; touch "$TEST_CWD/node_modules/.modules.yaml" ;;
  *) exit 0 ;;
esac
SH
cat > "$root/bin/node" <<'SH'
#!/usr/bin/env bash
case "$*" in
  *process.versions.node*) echo 24 ;;
  *packageManager*) echo pnpm@12.15.0 ;;
esac
SH
cat > "$root/bin/git" <<'SH'
#!/usr/bin/env bash
if [[ "$1" == -C ]]; then
  dir=$2; shift 2
  [[ "$dir" == "$TEST_CWD" ]] || exit 1
  case "$1" in
    rev-parse) if [[ "$2" == --git-common-dir ]]; then echo /root/projects/app-control-pediatrico/.git; else echo abcdef; fi ;;
    symbolic-ref) echo 'chore/test' ;;
    status|fetch|cat-file|switch|check-ignore) exit 0 ;;
    ls-files) [[ -f "$dir/.nuxtrc" && "$2" == --others ]] && echo .nuxtrc || : ;;
  esac
else
  case "$1" in
    rev-parse) case "$2" in --git-path) echo "$TEST_ROOT/preview-record.json" ;; --git-common-dir) echo /root/projects/app-control-pediatrico/.git ;; *) echo abcdef ;; esac ;;
    fetch|merge-base) exit 0 ;;
    diff) echo test/unit/sample.test.ts ;;
    branch) echo "${FAKE_BRANCH:-wrong/test}" ;;
  esac
fi
SH
cat > "$root/bin/paseo" <<'SH'
#!/usr/bin/env bash
case "$1 $2" in
  'workspace ls')
    if [[ $(cat "$TEST_ROOT/workspace") == present && -f "$TEST_ROOT/preview-record.json" ]]; then
      printf '[{"workspaceId":"preview-1","cwd":"%s","isolation":"worktree"}]\n' "$TEST_CWD"
    else echo '[]'; fi ;;
  'workspace create')
    mkdir -p "$TEST_CWD"
    echo present > "$TEST_ROOT/workspace"
    printf '[{"workspaceId":"preview-1","cwd":"%s","isolation":"worktree"}]\n' "$TEST_CWD" | jq '.[0]' ;;
  'workspace archive')
    [[ "$3" == preview-1 ]] || exit 1
    [[ ! -e "$TEST_CWD/.nuxtrc" && ! -e "$TEST_CWD/node_modules/.modules.yaml" ]] || { echo 'generated file blocks archive' >&2; exit 1; }
    if [[ "${FAIL_ARCHIVE:-}" == 1 ]]; then exit 1; fi
    echo archived > "$TEST_ROOT/workspace" ;;
  'script ls') printf '[{"scriptName":"web","lifecycle":"%s","publicProxyUrl":"https://preview.example.test"}]\n' "$(cat "$TEST_ROOT/state")" ;;
  'script start') echo running > "$TEST_ROOT/state" ;;
  'script stop') echo stopped > "$TEST_ROOT/state" ;;
esac
SH
cat > "$root/bin/curl" <<'SH'
#!/usr/bin/env bash
exit 0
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
export PLAYBOOK_INPUT_HEAD_SHA=abcdef PLAYBOOK_RUN_ID=test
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
export FAKE_BRANCH=chore/test
# Preview creates its own workspace; a failed archive retains the ownership record for retry.
(cd "$root" && "$scripts/preview.sh") > "$root/preview.out" 2>&1 || { cat "$root/preview.out"; exit 1; }
[[ -f "$root/preview-record.json" && -f "$TEST_CWD/.nuxtrc" ]]
export PLAYBOOK_INPUT_WORKSPACE_ID=another-workspace
if (cd "$root" && "$scripts/cleanup-preview.sh") > "$root/cleanup.out" 2>&1; then echo 'cleaned up another workspace' >&2; exit 1; fi
[[ -f "$root/preview-record.json" && -f "$TEST_CWD/.nuxtrc" && $(cat "$root/workspace") == present ]]
unset PLAYBOOK_INPUT_WORKSPACE_ID
export FAIL_ARCHIVE=1
if (cd "$root" && "$scripts/cleanup-preview.sh") > "$root/cleanup.out" 2>&1; then echo 'accepted failed archive' >&2; exit 1; fi
[[ -f "$root/preview-record.json" && ! -e "$TEST_CWD/.nuxtrc" ]]
unset FAIL_ARCHIVE
(cd "$root" && "$scripts/cleanup-preview.sh") > "$root/cleanup.out" 2>&1 || { cat "$root/cleanup.out"; exit 1; }
[[ ! -f "$root/preview-record.json" && $(cat "$root/workspace") == archived ]]
# A later retry recreates the preview without reusing the archived workspace ID.
(cd "$root" && "$scripts/preview.sh") > "$root/preview.out" 2>&1 || { cat "$root/preview.out"; exit 1; }
[[ -f "$root/preview-record.json" && -f "$TEST_CWD/.nuxtrc" && $(cat "$root/workspace") == present ]]
printf '%s\n' 'playbook scripts guard tests passed'
