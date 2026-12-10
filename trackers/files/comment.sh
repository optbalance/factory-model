#!/usr/bin/env bash
# usage: comment.sh <key>   adds the Markdown on stdin to the item's comments/, after the line
# 🏭 factory
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ $# = 1 ] || die "usage: comment.sh <key>"
item "$1"; mkdir -p "$DIR/comments"
tmp="$DIR/comments/.new.$$"; trap 'rm -f "$tmp"' EXIT
{ echo "$FACTORY_LINE"; cat; } > "$tmp"
mv "$tmp" "$DIR/comments/$(date -u +%Y%m%dT%H%M%S.%3NZ)-factory.md"
