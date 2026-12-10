#!/usr/bin/env bash
# usage: items.sh [<story>]   the board's stories, or one story's tasks: key, status, title,
# tab-separated. A status folder whose name isn't one of the contract's is `other`. Anything that
# isn't named as a key is skipped, with a warning.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ $# -le 1 ] || die "usage: items.sh [<story>]"
if [ $# = 1 ]; then
  item "$1"; [ "$KIND" = stories ] || die "not a story key: $1"
  kind=tasks; want="^$KEY-[1-9][0-9]*$"
else
  kind=stories; want="^$PREFIX-[1-9][0-9]*$"
  for f in "$BOARD"/stories/*/* "$BOARD"/tasks/*/*; do
    k=${f##*/}; shape="^$PREFIX-[1-9][0-9]*$"; [[ $f = "$BOARD"/tasks/* ]] && shape="^$PREFIX-[1-9][0-9]*-[1-9][0-9]*$"
    [ -d "$f" ] && [[ $k =~ $shape ]] || echo "tracker files: $f is not a folder named as a key ($PREFIX-3, its tasks $PREFIX-3-1), ignored" >&2
  done
fi
out=$(for d in "$BOARD/$kind"/*/*/; do
  d=${d%/}; key=${d##*/}; [[ $key =~ $want ]] || continue
  s=${d%/*}; s=${s##*/}; s=${s,,}; s=${s// /-}
  [[ $STATUSES = *" $s "* ]] || s=other
  title=$(title_of "$d/description.md")
  printf '%s\t%s\t%s\n' "$key" "$s" "${title:-$key}"
done | sort -V)
twice=$(cut -f1 <<<"$out" | uniq -d)
[ -z "$twice" ] || die "in more than one status (copied instead of moved?): ${twice//$'\n'/ }"
[ -z "$out" ] || printf '%s\n' "$out"
