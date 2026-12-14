#!/usr/bin/env bash
set -euo pipefail
id=${PLAYBOOK_INPUT_WORKSPACE_ID:-}
if [[ -z "$id" ]]; then
  printf '%s\n' '{"summary":"No preview workspace to clean up"}'
  exit 0
fi
# A successful merge already archives the preview; after-tasks also run on success.
if paseo workspace ls --json | jq -e --arg id "$id" '.[] | select(.workspaceId == $id)' > /dev/null; then
  paseo script stop web --workspace "$id"
  paseo workspace archive "$id"
fi
printf '%s\n' '{"summary":"Preview stopped and archived if still active"}'
