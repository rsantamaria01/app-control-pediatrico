#!/usr/bin/env bash
set -euo pipefail

failure() { printf '{"summary":%s}\n' "$(jq -Rn --arg message "$1" '$message')"; exit 1; }
run() { "$@" || failure "Failed: $*"; }
wait_heavy() {
  while pgrep -fa 'nuxt build|playwright|vitest' | grep -vE "playwright-mcp|@playwright/mcp|^($$|$PPID) " | grep -q .; do
    sleep 10
  done
}

[[ -f /root/.config/app-monitoreo-pediatrico/host-dev.env ]] || failure 'host-dev.env is missing'
set -a
# shellcheck disable=SC1091
source /root/.config/app-monitoreo-pediatrico/host-dev.env
set +a
export CI=true
[[ $(node -p 'process.versions.node.split(".")[0]') == 24 ]] || failure "Node 24 required by CI; found $(node --version)"
expected_pnpm=$(node -p 'require("./package.json").packageManager')
[[ "$expected_pnpm" == pnpm@* ]] || failure "Expected packageManager to pin pnpm; found $expected_pnpm"
[[ $(pnpm --version) == "${expected_pnpm#pnpm@}" ]] || failure "CI uses $expected_pnpm; host has pnpm $(pnpm --version)"
base=${PLAYBOOK_INPUT_TARGET_BRANCH:-feat/alpha}
case "$base" in feat/alpha|main) ;; *) failure "Unsupported base branch: $base" ;; esac
run git fetch origin "$base"
git merge-base --is-ancestor "origin/$base" HEAD || failure "Branch is behind origin/$base; rebase in the builder step"
changed=$(git diff --name-only "origin/$base...HEAD") || failure 'Cannot determine scoped diff'
printf 'Changed against origin/%s:\n%s\n' "$base" "$changed"
run pnpm lint
run pnpm typecheck
wait_heavy
run pnpm exec vitest run --maxWorkers=2
# Docker/Compose production-ops tests belong to GitHub CI; local integration tests share the host dev services.
# DB-constrained suites require dedicated disposable databases and run in GitHub CI.
# Run the integration files changed by this PR only when their dedicated environment is supplied.
mapfile -t integration < <(printf '%s\n' "$changed" | grep '^test/integration/.*\.test\.ts$' | grep -v 'production-ops.test.ts' || true)
for file in "${integration[@]}"; do
  if grep -q 'WHO_TEST_DATABASE_URL\|TEST_DATABASE_URL' "$file"; then
    [[ -n "${WHO_TEST_DATABASE_URL:-}${TEST_DATABASE_URL:-}" ]] || failure "Dedicated database environment is required for $file"
  fi
done
if (( ${#integration[@]} == 0 )); then
  integration=(test/integration/admin.test.ts test/integration/controls-review.test.ts test/integration/reminders.test.ts test/integration/security.test.ts test/integration/smtp-outbox.test.ts test/integration/smtp-settings.test.ts test/integration/smtp-test.test.ts test/integration/whatsapp.test.ts)
fi
if (( ${#integration[@]} )); then
  wait_heavy
  run pnpm exec vitest run -c vitest.integration.config.ts --maxWorkers=2 "${integration[@]}"
fi
printf '%s\n' '{"summary":"Local lint, typecheck, unit and scoped integration checks passed"}'
