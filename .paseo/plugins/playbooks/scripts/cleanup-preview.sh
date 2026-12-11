#!/usr/bin/env bash
set -euo pipefail
id=${PLAYBOOK_INPUT_WORKSPACE_ID:?Missing preview workspace ID}
paseo script stop web --workspace "$id"
paseo workspace archive "$id"
printf '%s\n' '{"summary":"Preview stopped and archived"}'
