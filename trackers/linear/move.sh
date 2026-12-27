#!/usr/bin/env bash
# usage: move.sh <key> <status>   sets the issue's workflow state, by its name, from its own team's
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ $# = 2 ] || die "usage: move.sh <key> <status>"
item "$1"
jq -e --arg s "$2" 'any(.[]; . == $s)' <<<"$STATUSES" >/dev/null || die "not a status: $2"
state=$(status_id "$2" "$ID")
gql 'mutation($id: String!, $s: String!) { issueUpdate(id: $id, input: {stateId: $s}) { success } }' \
  "$(jq -n --arg id "$ID" --arg s "$state" '{id: $id, s: $s}')" >/dev/null
