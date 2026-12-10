#!/usr/bin/env bash
# usage: comments.sh <key>   the item's comments (comments/*.md) not taken yet, oldest first, except
# the factory's own (first line 🏭 factory), each as **<author>**, <time>: and its body. The author
# is the file's owner, the time when it was last written. The newest time seen is recorded in
# $TRACKER_STATE/<key> as `comments`, so each comment is given once, and again if you edit it.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
. "$FACTORY_HOME/bin/lib/state.sh"
[ $# = 1 ] || die "usage: comments.sh <key>"
item "$1"; state="$TRACKER_STATE/$KEY"
[ -d "$DIR/comments" ] || exit 0
since=$(kv_get "$state" comments); newest=$since
list=$(find "$DIR/comments" -maxdepth 1 -type f -name '*.md' ! -name '.*' -size +0 -printf '%T@\t%u\t%p\n' | LC_ALL=C sort)
while IFS=$'\t' read -r -u 3 at author f; do
  [ -n "$at" ] && [[ $at > $since ]] || continue     # same width, so text order is time order
  newest=$at
  [ "$(head -n 1 "$f" | tr -d '\r')" != "$FACTORY_LINE" ] || continue
  printf '**%s**, %s:\n' "$author" "$(date -u -d "@$at" +%FT%TZ)"; cat "$f"; printf '\n\n'
done 3<<<"$list"
[ "$newest" = "$since" ] || kv_set "$state" comments "$newest"
