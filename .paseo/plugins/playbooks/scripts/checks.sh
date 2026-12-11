#!/usr/bin/env bash
set -euo pipefail

failure() { printf '{"summary":%s}\n' "$(jq -Rn --arg message "$1" '$message')"; exit 1; }
run() { "$@" || failure "Failed: $*"; }
wait_heavy() {
  while pgrep -fa 'nuxt build|playwright|vitest' | grep -vE "^($$|$PPID) " | grep -q .; do
    sleep 10
  done
}

[[ -f /root/.config/app-monitoreo-pediatrico/host-dev.env ]] || failure 'host-dev.env is missing'
set -a
# shellcheck disable=SC1091
source /root/.config/app-monitoreo-pediatrico/host-dev.env
set +a
export CI=true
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
mapfile -t integration < <(find test/integration -name '*.test.ts' ! -name 'production-ops.test.ts' | sort)
if (( ${#integration[@]} )); then
  wait_heavy
  run pnpm exec vitest run -c vitest.integration.config.ts --maxWorkers=2 "${integration[@]}"
fi
printf '%s\n' '{"summary":"Local lint, typecheck, unit and integration checks passed"}'
