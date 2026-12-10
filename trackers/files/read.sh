#!/usr/bin/env bash
# usage: read.sh <key>   prints the item's description.md
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ $# = 1 ] || die "usage: read.sh <key>"
item "$1"
[ -f "$DIR/description.md" ] || die "$KEY has no description.md ($DIR)"
cat "$DIR/description.md"
