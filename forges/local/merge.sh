#!/usr/bin/env bash
# Local forge: rebase the task's branch onto its base, then add it to the base as one commit,
# "factory: <id>", like a squash merge on a forge. A task's fix rounds and reworks don't each land
# on the base.
set -euo pipefail
. "$FACTORY_HOME/forges/state.sh"
head=$(git -C "$PRODUCT" symbolic-ref -q --short HEAD || true)
if [ "$head" = "$base" ]; then
  [ -z "$(git -C "$PRODUCT" status --porcelain)" ] || die "$PRODUCT has uncommitted changes"
else [ "$base" != main ] || die "$PRODUCT is not on main"; fi
git -C "$wt" rebase -q "$base" || { git -C "$wt" rebase --abort; die "$branch conflicts with $base; nothing merged"; }
old=$(git -C "$PRODUCT" rev-parse "refs/heads/$base")
c=$(git -C "$PRODUCT" commit-tree "$branch^{tree}" -p "$old" -m "factory: $id" -m "Task: $(sed -n 's/^# //p;T;q' "$RUNDIR/task.md")")
if [ "$head" = "$base" ]; then git -C "$PRODUCT" merge -q --ff-only "$c"
else git -C "$PRODUCT" update-ref "refs/heads/$base" "$c" "$old"; fi
state_set merged "$c"
