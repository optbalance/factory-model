#!/usr/bin/env bash
set -euo pipefail
. "$FACTORY_HOME/forges/state.sh"; . "$(dirname "$0")/lib.sh"
[ -z "$(state_get published)" ] || exit 0
push_branch published
