#!/usr/bin/env bash
# usage: read.sh <key>   prints the issue's description, as Linear's Markdown
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ $# = 1 ] || die "usage: read.sh <key>"
item "$1"
gql 'query($id: String!) { issue(id: $id) { description } }' "$(id_vars)" | jq -r '.issue.description // empty'
