# Sourced by the Linear tracker scripts. Linear's GraphQL API through curl and jq, signed in with a
# personal API key: LINEAR_API_KEY, from the environment or the factory's secrets file.
# Stories and tasks are both issues, keyed by their identifier (TA-12): a story is a top-level
# issue, a task a sub-issue of it. A body is the issue's description, a status one of its team's
# workflow states. TRACKER_PROJECT is the key of the team new items go to (TA).
# Which stories are the product's (tracker contract, Step 2): TRACKER_LABELS_ALL, required here,
# issue labels on the product's stories and tasks; TRACKER_LABELS_ANY, issue labels;
# TRACKER_ASSIGNEE, the story's assignee: `me` (whoever LINEAR_API_KEY belongs to) or an email.
die() { echo "tracker linear: $*" >&2; exit 1; }
command -v curl >/dev/null && command -v jq >/dev/null || die "curl and jq are needed on the host"
. "$FACTORY_HOME/bin/lib/env.sh"
factory_env_load LINEAR_API_KEY
[ -n "${LINEAR_API_KEY:-}" ] || die "LINEAR_API_KEY is not set (add it to ${factory_env/#$HOME/\~})"
[ -n "${TRACKER_LABELS_ALL:-}" ] \
  || die "factory.properties: tracker.labels.all is required (the labels on the product's stories and tasks, e.g. factory:shop)"
[[ ${TRACKER_ASSIGNEE:-} =~ ^(|me|[^@]+@[^@]+)$ ]] \
  || die "factory.properties: tracker.assignee is \`me\` or an email, not '$TRACKER_ASSIGNEE'"

# The contract's statuses (Step 2), and the first line of every comment the factory posts (Step 5)
STATUSES='["open","todo","refined","in-progress","blocked","in-review","done","canceled"]'
FACTORY_LINE='🏭 factory'

# gql <query> [variables-json]: prints the response's data. The key goes through a file descriptor,
# never on a command line where other users' ps would see it.
gql() {
  local resp
  resp=$(jq -n --arg q "$1" --argjson v "${2:-{\}}" '{query: $q, variables: $v}' \
    | curl -sS --fail-with-body -H @<(printf 'Authorization: %s\n' "$LINEAR_API_KEY") \
        -H 'Content-Type: application/json' --data @- https://api.linear.app/graphql) \
    || die "request failed: ${resp:-no response}"
  jq -e '.errors == null' >/dev/null <<<"$resp" || die "$(jq -c .errors <<<"$resp")"
  jq '.data' <<<"$resp"
}

# item <key>: sets ID, the issue's identifier. Keys may come back lowercased (ta-12). Call it
# directly, not in $( ), so that die stops the script.
item() { [[ $1 =~ ^[A-Za-z][A-Za-z0-9]*-[0-9]+$ ]] || die "not an issue key: $1"; ID=${1^^}; }

# id_vars: {"id": ID}, the variables of a query by key
id_vars() { jq -n --arg id "$ID" '{id: $id}'; }

# uuid: the issue's internal id, for inputs that take only that
uuid() { gql 'query($id: String!) { issue(id: $id) { id } }' "$(id_vars)" | jq -er .issue.id; }

# is_story: the issue is top-level (it has no parent)
is_story() { gql 'query($id: String!) { issue(id: $id) { parent { id } } }' "$(id_vars)" | jq -e '.issue.parent == null' >/dev/null; }

# team_id: the id of the team TRACKER_PROJECT names
team_id() {
  gql 'query($k: String!) { teams(filter: {key: {eq: $k}}) { nodes { id } } }' \
      "$(jq -n --arg k "$TRACKER_PROJECT" '{k: $k}')" \
    | jq -er '.teams.nodes[0].id // empty' || die "no team with the key $TRACKER_PROJECT"
}

# label_ids: a JSON array of the ids of TRACKER_LABELS_ALL, each the issue label of the workspace
# or of the team TRACKER_PROJECT names
label_ids() {
  local n ids=()
  IFS=, read -ra L <<<"$TRACKER_LABELS_ALL"
  for n in "${L[@]}"; do
    ids+=("$(gql 'query($n: String!) { issueLabels(filter: {name: {eqIgnoreCase: $n}}) { nodes { id team { key } } } }' \
        "$(jq -n --arg n "$n" '{n: $n}')" \
      | jq -er --arg k "$TRACKER_PROJECT" 'first(.issueLabels.nodes[] | select(.team == null or .team.key == $k) | .id) // empty')") \
      || die "no issue label named $n (create it in Linear's settings, Labels)"
  done
  printf '%s\n' "${ids[@]}" | jq -R . | jq -sc .
}

# filter <story|task>: the filter of the issues the factory sees. Stories: top-level, every label of
# TRACKER_LABELS_ALL, one of TRACKER_LABELS_ANY, assigned to TRACKER_ASSIGNEE. Tasks (asked for as a
# story's children): every label of TRACKER_LABELS_ALL, which write.sh puts on what it creates.
filter() {
  jq -nc --arg kind "$1" --arg all "$TRACKER_LABELS_ALL" --arg any "${TRACKER_LABELS_ANY:-}" \
      --arg who "${TRACKER_ASSIGNEE:-}" '
    def has: {labels: {some: {name: {eqIgnoreCase: .}}}};
    def list: split(",") | map(select(. != ""));
    {and: (($all | list | map(has))
      + (if $kind == "story" then [{parent: {null: true}}] else [] end)
      + (if $kind == "story" and ($any | list | length) > 0 then [{or: ($any | list | map(has))}] else [] end)
      + (if $kind == "story" and $who != "" then
           [{assignee: (if $who == "me" then {isMe: {eq: true}} else {email: {eqIgnoreCase: $who}} end)}]
         else [] end))}'
}

# norm: a status name as the contract writes it (In Progress → in-progress), in jq
NORM='ascii_downcase | gsub(" "; "-")'

# status_id <status> [<key>]: the id of the workflow state with the contract's name, in the team of
# the issue <key>, else of the team TRACKER_PROJECT names
status_id() {
  local q v at
  if [ -n "${2:-}" ]; then
    q='query($id: String!) { issue(id: $id) { team { states { nodes { id name } } } } }'
    v=$(jq -n --arg id "${2^^}" '{id: $id}'); at=.issue.team.states
  else
    q='query($k: String!) { teams(filter: {key: {eq: $k}}) { nodes { states { nodes { id name } } } } }'
    v=$(jq -n --arg k "$TRACKER_PROJECT" '{k: $k}'); at='.teams.nodes[0].states'
  fi
  gql "$q" "$v" | jq -er --arg s "$1" "first($at.nodes[] | select(.name | $NORM == \$s) | .id) // empty" \
    || die "no workflow state named $1 (name the team's states as the tracker contract, Step 2)"
}
