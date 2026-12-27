# Sourced by the GitHub forge scripts. gh works on the repository behind $FORGE_REMOTE, whatever the
# current directory: GH_REPO is [HOST/]OWNER/REPO, taken from the remote's URL.
command -v gh >/dev/null || die "gh (GitHub CLI) is not installed on the host"
url=$(git -C "$PRODUCT" config --get "remote.$FORGE_REMOTE.url") || die "$PRODUCT has no remote $FORGE_REMOTE"
[[ $url =~ ^(https://|ssh://)?([^@/]+@)?([^/:]+)[:/]([^/]+)/([^/]+)$ ]] \
  || die "can't read OWNER/REPO from the URL of $FORGE_REMOTE: $url"
GH_REPO="${BASH_REMATCH[3]}/${BASH_REMATCH[4]}/${BASH_REMATCH[5]%.git}"; export GH_REPO
pr=$(state_get pr)
# remark_reviews [after-id]: ids of the reviews that carry remarks, newer than after-id, oldest
# first: anyone's "Request changes", and the pull request author's "Comment" (the factory opens it
# as you, and GitHub doesn't let you request changes on your own pull request). Someone else's
# "Comment", approvals and conversation comments are discussion, never remarks.
remark_reviews() {
  local author; author=$(gh pr view "$pr" --json author --jq .author.login)
  [[ $author =~ ^[A-Za-z0-9-]+(\[bot\])?$ ]] || die "unexpected pull request author: $author"
  gh api --paginate "repos/{owner}/{repo}/pulls/$pr/reviews" \
    --jq ".[] | select((.state == \"CHANGES_REQUESTED\" or (.state == \"COMMENTED\" and .user.login == \"$author\")) and .id > ${1:-0}) | .id" | sort -n
}

push_branch() {
  local key=$1 last; last=$(state_get "$1")
  # Another machine's task: the remote has the branch, and this run never pushed it
  if [ -z "$last" ] && git -C "$PRODUCT" ls-remote --exit-code --heads "$FORGE_REMOTE" "refs/heads/$branch" >/dev/null; then
    die "$FORGE_REMOTE already has $branch, pushed from another machine: someone else runs a task with this id. Settle who runs it; nothing pushed."
  fi
  sha=$(git -C "$PRODUCT" rev-parse "refs/heads/$branch")
  git -C "$PRODUCT" push -q --force-with-lease="refs/heads/$branch:$last" "$FORGE_REMOTE" "$branch:refs/heads/$branch" \
    || die "push refused: $branch on $FORGE_REMOTE isn't what this run last pushed (someone else pushed to it); nothing pushed"
  state_set "$key" "$sha"
}

open_review() {
  # section <heading>: the markdown section of REPORT.md whose heading starts with <heading>
  report="$RUNDIR/REPORT.md"; [ -f "$report" ] || report="$wt/REPORT.md"
  section() {
    [ -f "$report" ] || return 0
    awk -v want="$(tr '[:upper:]' '[:lower:]' <<<"$1")" '
      /^#+[[:space:]]/ { h = tolower($0); sub(/^#+[[:space:]]*/, "", h); on = (index(h, want) == 1) }
      on' "$report"
  }
  body="$RUNDIR/pr-body.md"
  { [ "$(cat "$RUNDIR/verdict" 2>/dev/null)" = approve ] \
      || printf '> **The AI reviewer objects to this change** (it ended %s after your remarks): read its review at the end.\n\n' "$(cat "$RUNDIR/verdict" 2>/dev/null)"
    if [ -f "$report" ]; then cat "$report"; else echo "(no REPORT.md)"; fi
    last=$(ls "$RUNDIR"/review-[0-9]*.md 2>/dev/null | sort -V | tail -1 || true)
    [ -z "$last" ] || { printf '\n---\n\n## AI review (%s)\n\n' "$(basename "$last" .md)"; cat "$last"; }
    u=$("$FACTORY_HOME/bin/metrics" --summary "$RUNDIR")
    if [ -n "$u" ]; then printf '\n---\n\nUsage: %s\n' "$u"; fi
  } > "$body"
  if [ -z "$pr" ]; then
    # The title starts "factory: <id> ": a squash merge's commit then still names the task (bin/lib/tracker/sync.sh, merged)
    ticket=$(sed -n 's/^ticket:[[:space:]]*\([^[:space:]]*\).*/\1/p;T;q' "$RUNDIR/task.md" 2>/dev/null || true)
    url=$(gh pr create --base "$base" --head "$branch" --title "factory: $id${ticket:+ ($ticket)}" --body-file "$body")
    state_set pr "${url##*/}"; state_set url "$url"
    state_set answered "$(ls "$RUNDIR"/user-review-*.md 2>/dev/null | wc -l || true)"   # nothing to answer on a new PR
  else
    [ "$(gh pr view "$pr" --json state --jq .state)" != CLOSED ] || gh pr reopen "$pr" >/dev/null
    gh pr edit "$pr" --body-file "$body" >/dev/null; url=$(state_get url)
  fi
}
