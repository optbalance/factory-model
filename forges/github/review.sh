#!/usr/bin/env bash
set -euo pipefail
. "$FACTORY_HOME/forges/state.sh"; . "$(dirname "$0")/lib.sh"
git -C "$PRODUCT" ls-remote --exit-code --heads "$FORGE_REMOTE" "refs/heads/$branch" >/dev/null \
  || die "$FORGE_REMOTE has no $branch to open a review of"
open_review
echo "$url"
