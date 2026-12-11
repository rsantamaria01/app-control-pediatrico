#!/usr/bin/env bash
set -euo pipefail
id=${PLAYBOOK_INPUT_WORKSPACE_ID:?Missing preview workspace ID}
paseo script stop web --workspace "$id"
# The run's workspace is archived by workspace.archive: on_end.
printf '%s\n' '{"summary":"Preview stopped; workspace archive follows the run"}'
