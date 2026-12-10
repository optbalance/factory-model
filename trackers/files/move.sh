#!/usr/bin/env bash
# usage: move.sh <key> <status>   moves the item's folder into the status's folder
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ $# = 2 ] || die "usage: move.sh <key> <status>"
item "$1"
[[ $2 != *' '* && $STATUSES = *" $2 "* ]] || die "not a status: $2"
to="$BOARD/$KIND/$2"
[ "${DIR%/*}" != "$to" ] || exit 0
mkdir -p "$to"; mv -T "$DIR" "$to/$KEY"
