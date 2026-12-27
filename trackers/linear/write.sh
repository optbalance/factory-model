#!/usr/bin/env bash
# usage: write.sh <key>|- <story>|- <title>   body on stdin; prints the item's key
# Key - and story -: creates a top-level issue (a story) in open. Key - and a story: creates a
# sub-issue of it (a task) in todo. Both go to the team TRACKER_PROJECT names and get the labels of
# TRACKER_LABELS_ALL. A key: replaces that issue's title and description, leaving its status,
# labels and parent alone.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ $# = 3 ] || die "usage: write.sh <key>|- <story>|- <title>"
body=$(mktemp); trap 'rm -f "$body"' EXIT
cat > "$body"                     # stored as Markdown: Linear may reformat it, keeping lines as lines

if [ "$1" != - ]; then
  item "$1"
  vars=$(jq -n --arg id "$ID" --arg t "$3" --rawfile b "$body" '{id: $id, i: {title: $t, description: $b}}')
  gql 'mutation($id: String!, $i: IssueUpdateInput!) { issueUpdate(id: $id, input: $i) { issue { identifier } } }' \
    "$vars" | jq -r .issueUpdate.issue.identifier
  exit 0
fi

team=$(team_id); labels=$(label_ids)
if [ "$2" = - ]; then parent=null; state=$(status_id open)
else item "$2"; is_story || die "not a story (a top-level issue): $2"; parent=$(uuid | jq -R .); state=$(status_id todo); fi
vars=$(jq -n --arg team "$team" --arg s "$state" --argjson l "$labels" --argjson p "$parent" --arg t "$3" \
  --rawfile b "$body" '{i: ({teamId: $team, stateId: $s, labelIds: $l, title: $t, description: $b}
                          + (if $p == null then {} else {parentId: $p} end))}')
gql 'mutation($i: IssueCreateInput!) { issueCreate(input: $i) { issue { identifier } } }' "$vars" \
  | jq -r .issueCreate.issue.identifier
