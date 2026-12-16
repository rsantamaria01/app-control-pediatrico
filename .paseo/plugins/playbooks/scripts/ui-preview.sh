#!/usr/bin/env bash
# ui_preview: serves the run's current commit from the run's own Paseo workspace (one sidebar row per run)
# and returns its tunnel URL for ui_gate. Exit 75 = not ready yet (the step polls).
#
# The run's commits live in the plugin worktree ($PLAYBOOK_WORKSPACE, branch playbooks/<pb>-<id>-wt).
# The run's Paseo workspace ($PLAYBOOK_ORIGINAL_WORKSPACE, the row named after the job) stays at the
# base, and its `web` service (paseo.json) serves that folder. The plugin's isolation guard snapshots
# that checkout (HEAD + `git status --porcelain --untracked-files=all`) and accepts a HEAD that only
# moved forward from its baseline while the status is unchanged. So this script:
#   1. moves the workspace's HEAD to the run's HEAD (`git reset --keep`; the baseline must be an ancestor);
#   2. installs dependencies there (gitignored), hard-linking the plugin worktree's when the lockfile matches;
#   3. (re)starts the workspace's `web` service and waits for a healthy tunnel;
#   4. fails if serving left files that `git status` shows: they would trip the guard, so gitignore them.
# Never creates another workspace. merge-pr.sh stops the service; archiving the run's workspace removes the rest.
set -euo pipefail

# --- per repo ---------------------------------------------------------------------------------
APP_DIR="."         # folder with package.json and the lockfile, relative to the repo root
LOCKFILE="pnpm-lock.yaml"
install_deps() { pnpm install --frozen-lockfile; }
# -----------------------------------------------------------------------------------------------

runs_dir="${PLAYBOOK_RUNS_DIR:-/root/.paseo/plugin-data/lerenn/paseo-playbooks/runs}"
run_file="$runs_dir/${PLAYBOOK_RUN_ID:?}.json"
fail() { jq -cn --arg s "ui_preview: $1" '{outcome: "failure", summary: $s}'; exit 1; }

ws="$(jq -er .workspaceId "$run_file")"
src="${PLAYBOOK_WORKSPACE:?}"
dst="${PLAYBOOK_ORIGINAL_WORKSPACE:-$(jq -er .workspaceDir "$run_file")}"
baseline="$(jq -r '.worktree.workspaceSnapshot // empty' "$run_file")"
base_head="$(head -n1 <<<"$baseline")"
base_status="$(tail -n +2 <<<"$baseline")"
head="$(git -C "$src" rev-parse HEAD)"
restart=0

# 1. The workspace follows the run's HEAD, forward only.
if [[ "$src" != "$dst" && "$(git -C "$dst" rev-parse HEAD)" != "$head" ]]; then
  anchor="${base_head:-$(git -C "$dst" rev-parse HEAD)}"
  git -C "$dst" merge-base --is-ancestor "$anchor" "$head" \
    || fail "the run's HEAD ${head:0:8} does not descend from the workspace's guard baseline ${anchor:0:8}; moving the workspace there would trip the isolation guard"
  git -C "$dst" reset -q --keep "$head" || fail "could not move $dst to ${head:0:8} (git reset --keep)"
  restart=1
fi

# 2. Dependencies where the app is served.
app="$dst/$APP_DIR"
stamp="$app/node_modules/.ui-preview-lock"
want="$(sha256sum "$app/$LOCKFILE" | cut -d' ' -f1)"
if [[ "$(cat "$stamp" 2>/dev/null || true)" != "$want" ]]; then
  rm -rf "$app/node_modules"
  if [[ "$src" != "$dst" && -d "$src/$APP_DIR/node_modules" ]] && cmp -s "$src/$APP_DIR/$LOCKFILE" "$app/$LOCKFILE"; then
    cp -al "$src/$APP_DIR/node_modules" "$app/node_modules"
    rm -rf "$app/node_modules/.cache" "$app/node_modules/.vite"   # caches are rewritten in place: never share them
  else
    (cd "$app" && install_deps) >&2
  fi
  echo "$want" >"$stamp"
  restart=1
fi

# 3. The workspace's own web service.
state="$(paseo script ls --workspace "$ws" --json)"
lifecycle="$(jq -r '.[] | select(.scriptName == "web") | .lifecycle // empty' <<<"$state")"
if [[ "$restart" == 1 && "$lifecycle" == running ]]; then
  paseo script stop web --workspace "$ws" >&2
  lifecycle=stopped
fi
if [[ "$lifecycle" != running ]]; then
  paseo script start web --workspace "$ws" >&2
  echo "Started web in $ws at ${head:0:8}" >&2
  exit 75
fi

# 4. Serving must not leave anything the isolation guard would see.
now_status="$(git -C "$dst" status --porcelain=v1 --untracked-files=all)"
extra="$(grep -vxF -f <(printf '%s\n' "$base_status") <<<"$now_status" | grep . || true)"
[[ -z "$extra" ]] || fail "serving changed the run's workspace checkout ($(tr '\n' ' ' <<<"$extra")); the isolation guard would fail the run. Gitignore these paths in the repo."

url="$(jq -r '.[] | select(.scriptName == "web" and .health == "healthy" and .tunnel.state == "ready") | .tunnel.url // empty' <<<"$state")"
[[ "$url" =~ ^https://[^[:space:]]+$ ]] || { echo "Waiting for a healthy web service and tunnel in $ws" >&2; exit 75; }
jq -cn --arg url "$url" --arg ws "$ws" --arg sha "${head:0:8}" \
  '{summary: ("UI preview of " + $sha + " ready: " + $url), outputs: {preview_url: $url, workspace_id: $ws}}'
