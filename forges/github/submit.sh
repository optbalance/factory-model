#!/usr/bin/env bash
# GitHub forge: push the task's branch and open its pull request against its base, or update both after a rework.
# Prints the pull request's URL.
set -euo pipefail
. "$FACTORY_HOME/forges/state.sh"; . "$(dirname "$0")/lib.sh"
# The pull request is against the remote's base (FORGE_BASE): local commits on the base would show
# up in it
git -C "$PRODUCT" fetch -q "$FORGE_REMOTE" "$base" || die "$FORGE_REMOTE has no branch $base to open the pull request against"
ahead=$(git -C "$PRODUCT" rev-list --count "$FORGE_REMOTE/$base..$base")
[ "$ahead" = 0 ] || die "$base has $ahead commit(s) that $FORGE_REMOTE/$base doesn't; push $base first, or the pull request would include them"
# Up to date with the remote's base: forges often require it, and a conflict is better found now
git -C "$wt" rebase -q "$FORGE_REMOTE/$base" \
  || { git -C "$wt" rebase --abort; die "$branch conflicts with $FORGE_REMOTE/$base; nothing pushed"; }
push_branch pushed
open_review

# After a rework: say what was addressed, with the implementer's answers
n=$(ls "$RUNDIR"/user-review-*.md 2>/dev/null | wc -l || true)
answered=$(state_get answered); answered=${answered:-0}
if [ "$n" -gt "$answered" ]; then
  { printf 'Addressed your review in %s.\n\n' "$sha"; section "Review answers"; } > "$RUNDIR/pr-comment.md"
  gh pr comment "$(state_get pr)" --body-file "$RUNDIR/pr-comment.md" >/dev/null
  state_set answered "$n"
fi
echo "$url"
