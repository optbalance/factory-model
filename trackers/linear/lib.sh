# Sourced by the Linear tracker scripts. Linear's GraphQL API through curl and jq, signed in with a
# personal API key: LINEAR_API_KEY, from the environment or the factory's secrets file.
# A story is a Linear project, its key the project's slugId (df9d7ddeed9a), its body the project's
# content, its status one of the workspace's project statuses. A task is an issue in that project,
# its key the issue's identifier (NTG-12), its body the description, its status one of the team's
# workflow states. TRACKER_PROJECT is the key of the team new tasks go to (NTG).
# Which stories are the product's (tracker contract, Step 2): TRACKER_LABELS_ALL, required here,
# each a project label on the product's stories and an issue label on its tasks; TRACKER_LABELS_ANY,
# project labels; TRACKER_ASSIGNEE, the project's lead: `me` (whoever LINEAR_API_KEY belongs to) or
# an email.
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

# item <key>: sets KIND (project or issue) and ID (the slugId, or the identifier). Keys may come
# back lowercased (ntg-12). Call it directly, not in $( ), so that die stops the script.
item() {
  if [[ $1 =~ ^[0-9a-fA-F]{12}$ ]]; then KIND=project ID=${1,,}
  elif [[ $1 =~ ^[A-Za-z]+-[0-9]+$ ]]; then KIND=issue ID=${1^^}
  else die "not a project or issue key: $1"; fi
}

# id_vars: {"id": ID}, the variables of a query by key
id_vars() { jq -n --arg id "$ID" '{id: $id}'; }

# uuid: the item's internal id, for inputs that take only that
uuid() { gql "query(\$id: String!) { $KIND(id: \$id) { id } }" "$(id_vars)" | jq -er ".$KIND.id"; }

# team_id: the id of the team TRACKER_PROJECT names
team_id() {
  gql 'query($k: String!) { teams(filter: {key: {eq: $k}}) { nodes { id } } }' \
      "$(jq -n --arg k "$TRACKER_PROJECT" '{k: $k}')" \
    | jq -er '.teams.nodes[0].id // empty' || die "no team with the key $TRACKER_PROJECT"
}

# label_ids <project|issue>: a JSON array of the ids of TRACKER_LABELS_ALL, each the project label,
# or the issue label of the workspace or the team, of that name
label_ids() {
  local f=${1}Labels n ids=()
  IFS=, read -ra L <<<"$TRACKER_LABELS_ALL"
  for n in "${L[@]}"; do
    ids+=("$(gql "query(\$n: String!) { $f(filter: {name: {eqIgnoreCase: \$n}}) { nodes { id team { key } } } }" \
        "$(jq -n --arg n "$n" '{n: $n}')" \
      | jq -er --arg k "$TRACKER_PROJECT" "first(.$f.nodes[] | select(.team == null or .team.key == \$k) | .id) // empty")") \
      || die "no $1 label named $n (create it in Linear's settings, Labels)"
  done
  printf '%s\n' "${ids[@]}" | jq -R . | jq -sc .
}

# filter <project|issue>: the filter of the items the factory sees. Projects (stories): every label
# of TRACKER_LABELS_ALL, one of TRACKER_LABELS_ANY, the lead TRACKER_ASSIGNEE. Issues (tasks): every
# label of TRACKER_LABELS_ALL, which write.sh puts on what it creates.
filter() {
  jq -nc --arg kind "$1" --arg all "$TRACKER_LABELS_ALL" --arg any "${TRACKER_LABELS_ANY:-}" \
      --arg who "${TRACKER_ASSIGNEE:-}" '
    def has: {labels: {some: {name: {eqIgnoreCase: .}}}};
    def list: split(",") | map(select(. != ""));
    {and: (($all | list | map(has))
      + (if $kind == "project" and ($any | list | length) > 0 then [{or: ($any | list | map(has))}] else [] end)
      + (if $kind == "project" and $who != "" then
           [{lead: (if $who == "me" then {isMe: {eq: true}} else {email: {eqIgnoreCase: $who}} end)}]
         else [] end))}'
}

# norm: a status name as the contract writes it (In Progress → in-progress), in jq
NORM='ascii_downcase | gsub(" "; "-")'

# status_id <project|issue> <status>: the id of the project status, or the team's workflow state,
# with the contract's name
status_id() {
  local q at
  if [ "$1" = project ]; then q='{ projectStatuses { nodes { id name } } }'; at=.projectStatuses
  else
    q='query($k: String!) { teams(filter: {key: {eq: $k}}) { nodes { states { nodes { id name } } } } }'
    at='.teams.nodes[0].states'
  fi
  gql "$q" "$(jq -n --arg k "$TRACKER_PROJECT" '{k: $k}')" \
    | jq -er --arg s "$2" "first($at.nodes[] | select(.name | $NORM == \$s) | .id) // empty" \
    || die "no $1 status named $2"
}
