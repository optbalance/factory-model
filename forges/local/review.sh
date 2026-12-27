#!/usr/bin/env bash
set -euo pipefail
. "$FACTORY_HOME/forges/state.sh"
[ -z "$(state_get decision)" ] || state_set decision ""
