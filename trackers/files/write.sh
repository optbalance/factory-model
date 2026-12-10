#!/usr/bin/env bash
# usage: write.sh <key>|- <story>|- <title>   body on stdin; prints the item's key
# Key - and story -: creates a story in open, with the next free number. Key - and a story: creates
# a task of that story in todo. A key: replaces that item's description.md, leaving its status and
# comments alone. The title is kept as the body's first heading: put above a body that has another.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ $# = 3 ] || die "usage: write.sh <key>|- <story>|- <title>"
title=$(tr '\t\r\n' '   ' <<<"$3" | sed 's/^ *//; s/ *$//'); [ -n "$title" ] || die "no title"
new="$BOARD/.new.$$"; trap 'rm -rf "$new"' EXIT     # built aside, then renamed: never seen half-written
mkdir -p "$new/comments"; cat > "$new/body"
{ [ "$(title_of "$new/body")" = "$title" ] || printf '# %s\n\n' "$title"; cat "$new/body"; } > "$new/description.md"
rm "$new/body"

if [ "$1" != - ]; then
  item "$1"
  mv "$new/description.md" "$DIR/description.md"
  echo "$KEY"; exit 0
fi

if [ "$2" = - ]; then kind=stories base=$PREFIX status=open
else item "$2"; [ "$KIND" = stories ] || die "not a story key: $2"; kind=tasks base=$KEY status=todo; fi
exec 5> "$BOARD/.lock"; flock 5                      # two creations at once don't take the same number
n=0
for d in "$BOARD/$kind"/*/"$base"-*/; do
  d=${d%/}; m=${d##*/}; m=${m#"$base"-}
  [[ $m =~ ^[1-9][0-9]*$ ]] && [ "$m" -gt $n ] && n=$m
done
key=$base-$((n + 1))
mv -T "$new" "$BOARD/$kind/$status/$key"
echo "$key"
