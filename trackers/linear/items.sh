#!/usr/bin/env bash
# usage: items.sh [<story>]   the stories (top-level issues), or one story's tasks (its sub-issues),
# that the factory sees (filter, lib.sh): key, status, title, tab-separated. A status whose name
# isn't one of the contract's is `other`.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ $# -le 1 ] || die "usage: items.sh [<story>]"
if [ $# = 1 ]; then
  item "$1"; is_story || die "not a story (a top-level issue): $1"
  vars=$(jq -n --arg id "$ID" --argjson f "$(filter task)" '{id: $id, f: $f}'); at=.issue.children
  q='query($id: String!, $f: IssueFilter, $after: String) { issue(id: $id) {
       children(first: 100, after: $after, filter: $f) {
       pageInfo { hasNextPage endCursor } nodes { key: identifier title status: state { name } } } } }'
else
  vars=$(jq -n --argjson f "$(filter story)" '{f: $f}'); at=.issues
  q='query($f: IssueFilter, $after: String) {
       issues(first: 100, after: $after, filter: $f) {
       pageInfo { hasNextPage endCursor } nodes { key: identifier title status: state { name } } } }'
fi
after=null
while :; do
  res=$(gql "$q" "$(jq -c --argjson a "$after" '. + {after: $a}' <<<"$vars")" | jq "$at")
  jq -r --argjson known "$STATUSES" ".nodes[] | (.status.name | $NORM) as \$s
    | [.key, (if any(\$known[]; . == \$s) then \$s else \"other\" end), (.title | gsub(\"[\t\r\n]\"; \" \"))]
    | @tsv" <<<"$res"
  [ "$(jq -r .pageInfo.hasNextPage <<<"$res")" = true ] || break
  after=$(jq .pageInfo.endCursor <<<"$res")
done
