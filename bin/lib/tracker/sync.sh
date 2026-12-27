# Sourced by bin/tracker, which has checked the arguments and set PRODUCT, TRACKER_STATE and t().
# sync [--no-new|--no-forge]: one pass over the board (Module 11, item 5), under a lock per
# product. bin/sync runs it after the forge's pass (bin/review sync): --no-new when that failed or
# main is red, --no-forge when the forge is paused (the forge isn't asked, no task starts). Plans
# and batches run in the background, detached, so a pass takes seconds; the next pass sees how
# they ended.
# State in $TRACKER_STATE/<key>: `plan` (a story's latest plan run dir) and `run` (a task's latest
# run dir), relative to $FACTORY_HOME/runs so the factory can move; runs/<timestamp>.exit holds a batch's fan-out exit code once it ends. A plan or batch
# that died without finishing (a reboot) is started again: its lock tells (bin/lib/lock.sh).
flag=${1:-}
[ -n "${FACTORY_STARTED:-}" ] || die "start it through bin/start (bin/start bin/sync <product-dir>): the planners and tasks it starts need the secrets"
exec 9> "$TRACKER_STATE/sync.lock"
flock -n 9 || { echo "sync: another sync of this product is running"; exit 0; }
MAX_RUNNING=3

. "$FACTORY_HOME/bin/lib/lock.sh"
# dir_get <key> <name> / dir_set <key> <name> <dir>: a run dir kept relative to runs/ (an absolute
# value, written before that, is read as it is)
dir_get() { local v; v=$(kv_get "$TRACKER_STATE/$1" "$2"); case $v in ''|/*) echo "$v" ;; *) echo "$FACTORY_HOME/runs/$v" ;; esac; }
dir_set() { kv_set "$TRACKER_STATE/$1" "$2" "${3#"$FACTORY_HOME/runs/"}"; }
say() { echo "$(date '+%F %T') sync: $*"; }          # dated: a timer appends passes to one log
# detach <lock-file> <log> <command...>: runs it in the background, in its own session, holding
# the lock on <lock-file> (taken here, before it starts) until it and its children end
detach() {
  local lock=$1 log=$2; shift 2
  exec 7> "$lock"; flock 7
  setsid "$@" < /dev/null > "$log" 2>&1 9>&- &
  exec 7>&-
}
move() { t move "$1" "$2" && say "$1 → $2"; }       # move <key> <status>
note() { t comment "$1"; }                         # note <key> < markdown
# merged <id> <base>: the base has the task's commit (decided by git, not by the task's status). No grep -q:
# it would stop reading early, and git's failed write would count under pipefail.
merged() { git -C "$PRODUCT" log --format=%s "$2" 2>/dev/null | grep -E "^factory: ${1//./\\.}( |$)" > /dev/null; }
base_of() { echo "${sbase[$1]:-main}"; }
list() { local x; IFS=, read -ra L <<<"$1"; for x in "${L[@]}"; do x=${x//[[:space:]]/}; x=${x#./}; x=${x%/}; [ -z "$x" ] || echo "$x"; done; }
# overlaps <touches> <touches>: a path in one is a path in the other, or a directory holding it.
# A task without touches overlaps everything.
overlaps() {
  local a b A B; mapfile -t A < <(list "$1"); mapfile -t B < <(list "$2")
  [ ${#A[@]} -gt 0 ] && [ ${#B[@]} -gt 0 ] || return 0
  for a in "${A[@]}"; do for b in "${B[@]}"; do
    [ "$a" = "$b" ] || [[ $a == "$b"/* ]] || [[ $b == "$a"/* ]] && return 0
  done; done; return 1
}

stories=$(t items)                                 # an assignment, so a failed call stops here
declare -A sstatus skey stitle sbase                           # skey: a story's key by its lowercased key (depends_on)
while IFS=$'\t' read -r -u 3 key status title; do
  [ -n "$key" ] || continue; sstatus[$key]=$status; skey[${key,,}]=$key; stitle[$key]=$title
done 3<<<"$stories"
story_branches=$(story_branching "$PRODUCT") || exit 2
for s in "${!sstatus[@]}"; do
  [ "$story_branches" = true ] && [[ ${sstatus[$s]} = in-progress || ${sstatus[$s]} = in-review ]] || continue
  sbase[$s]=$(story_branch "$PRODUCT" "$s") || exit 2
done
story_rd() { echo "$FACTORY_HOME/runs/story/$product/story-${1,,}"; }

# 1. Each started task: where its run stands, and the status that goes with it.
phase() {  # phase <task-run-dir>
  local rd=$1
  if merged "$(basename "$rd")" "$(task_base "$rd")"; then echo done
  elif run_alive "$rd"; then echo in-progress
  elif [ ! -f "$rd/status" ]; then
    if rework_interrupted "$rd"; then echo wait            # bin/review sync runs it again
    elif lock_held "$(dirname "$rd").lock"; then echo in-progress   # the batch is starting it
    elif [ -f "$(dirname "$rd").exit" ]; then echo failed  # the batch ended without a result for it
    else echo died; fi                                 # the batch died (a reboot): run it again
  elif [ "$flag" = --no-forge ]; then echo wait     # the forge is paused: ask it after resume
  else
    case $("$FACTORY_HOME/bin/forge" status "$PRODUCT" "$rd" 2>/dev/null || echo error) in
      pending|approved) echo in-review ;;
      changes-requested|error) echo wait ;;         # the rework is starting (bin/review sync); or ask again next pass
      merged) echo wait ;;                          # merged on the forge, main not pulled yet: done once it is
      closed) echo closed ;;
      *) echo red ;;                                # not submitted: red, or the AI reviewer objects
    esac
  fi
}
declare -A tstatus tstory trun ttitle
for s in "${!sstatus[@]}"; do
  [ "${sstatus[$s]}" = in-progress ] || continue
  tasks=$(t items "$s")
  while IFS=$'\t' read -r -u 3 key status title; do
    [ -n "$key" ] || continue
    tstatus[$key]=$status; tstory[$key]=$s; trun[$key]=$(dir_get "$key" run); ttitle[$key]=$title
    rd=${trun[$key]}
    case "$status" in in-progress|in-review) [ -n "$rd" ] || continue ;; *) continue ;; esac
    want=$(phase "$rd")
    [ "$want" != "$status" ] && [ "$want" != wait ] || continue
    case "$want" in
      done)        move "$key" done ;;
      in-progress) printf 'Rework started on your review remarks.\n' | note "$key"; move "$key" in-progress ;;
      in-review)   url=$(kv_get "$rd/forge-state" url)          # none on the local forge
                   printf 'Ready for your review: %s\n' "${url:-run \`bin/start bin/review\` in the product repo}" | note "$key"
                   move "$key" in-review; want=in-review ;;
      failed)      { echo 'The batch ended without running this task. The end of its log:'; echo; echo '```'
                     tail -20 "$(dirname "$rd").log"; echo '```'; } | note "$key"
                   move "$key" blocked; want=blocked ;;
      closed)      printf 'The review was closed without a merge. Edit the task or comment, then move it to todo to run it again from its base branch.\n' | note "$key"
                   move "$key" blocked; want=blocked ;;
      died)        say "$key: its run stopped without finishing; it runs again"
                   want=restart ;;                  # step 4 starts it again; its status stays in-progress
      red)         { echo 'Not ready for review. Edit the task or comment, then move it to todo to run it again from its base branch.'; echo; echo '```'
                     "$FACTORY_HOME/bin/collect" "$rd"; echo '```'; } | note "$key"
                   move "$key" blocked; want=blocked ;;
    esac
    tstatus[$key]=$want
  done 3<<<"$tasks"
done

# 2. Each story in todo: plan it in the background, unless a plan runs already or one of its tasks
# runs or waits for review (a re-plan would cancel it). The plan moves the story itself (bin/lib/tracker/plan.sh).
while IFS=$'\t' read -r -u 3 key status _; do
  [ "$status" = todo ] || continue
  rd=$(dir_get "$key" plan)
  if [ -n "$rd" ] && [ ! -f "$rd/exit" ]; then
    lock_held "$rd/running.lock" && { say "$key: planning"; continue; }
    say "$key: its plan stopped without finishing; planning again"
  fi
  tasks=$(t items "$key")
  if grep -qE $'\t(in-progress|in-review)\t' <<<"$tasks"; then
    say "$key: in todo, but its tasks run or wait for review; not planned again (move it back to in-progress)"; continue
  fi
  base="$FACTORY_HOME/runs/plan-${key,,}"; mkdir -p "$base"
  rd="$base/$(( $(find "$base" -mindepth 1 -maxdepth 1 -type d | wc -l) + 1 ))"; mkdir "$rd"
  dir_set "$key" plan "$rd"
  PLAN_RUN=$rd detach "$rd/running.lock" "$rd/plan.log" "$FACTORY_HOME/bin/tracker" plan "$PRODUCT" "$key"
  say "$key: planning started, $rd"
done 3<<<"$stories"

# 3 and 4. Each story in in-progress: start the tasks that can run, up to MAX_RUNNING for the
# product. A task runs under its name, <key, lowercased>-<id> (tracker contract, Step 5): its task
# file, run dir, worktree and branch. It can run when its depends_on are met (the story's tasks
# with those ids are merged; a story key: that story is done), and its
# touches overlap no running task's, nor one started now. A task in todo with a branch or worktree
# was blocked and moved back by you: bin/cleanup first (its work goes to abandoned.patch).
running=0; busy=()                                 # touches of tasks not merged yet
for key in "${!tstatus[@]}"; do
  case "${tstatus[$key]}" in in-progress|in-review) ;; *) continue ;; esac
  [ "${tstatus[$key]}" = in-progress ] && running=$((running + 1))
  rd=${trun[$key]}; [ -n "$rd" ] && [ -f "$rd.md" ] && busy+=("$(task_field touches < "$rd.md")") || busy+=("")
done
name() { echo "${1,,}-$2"; }                      # name <key> <id>
# deps_ok <story> <depends_on>: an id is a task of the same story, found by the name of its latest
# run: a task that never ran isn't merged
deps_ok() {
  local d k met; while read -r d; do
    if [ -n "${skey[${d,,}]:-}" ]; then [ "${sstatus[${skey[${d,,}]}]}" = done ] || return 1; continue; fi
    met=0
    for k in "${!tstory[@]}"; do
      [ "${tstory[$k]}" = "$1" ] && [ "$(basename "${trun[$k]:-/}")" = "$(name "$k" "$d")" ] || continue
      merged "$(name "$k" "$d")" "$(base_of "$1")" && met=1; break
    done
    [ $met = 1 ] || return 1
  done < <(list "$2")
}
prefix=$(branch_prefix "$PRODUCT") || exit 2
declare -A ready=()
base_ready() {
  local b rd; b=$(base_of "$1")
  [ "$b" != main ] && [ -z "${ready[$1]:-}" ] || return 0
  rd=$(story_rd "$1"); mkdir -p "$rd"; echo "$b" > "$rd/branch"; echo main > "$rd/base"; echo "$1" > "$rd/story"
  if ! git -C "$PRODUCT" show-ref -q --verify "refs/heads/$b"; then
    git -C "$PRODUCT" branch "$b" main || { say "$1: creating its branch $b failed; its tasks wait"; return 1; }
    say "$1: branch $b created from main"
  fi
  "$FACTORY_HOME/bin/forge" push "$PRODUCT" "$rd" || { say "$1: publishing its branch $b failed; its tasks wait"; return 1; }
  ready[$1]=1
}
if [ "$flag" = --no-new ]; then
  say "no new tasks started: bin/review sync failed, or main is red (see above)"
elif [ "$flag" != --no-forge ]; then
  RUN="$FACTORY_HOME/runs/$(date +%Y%m%d-%H%M%S)"; mkdir -p "$TRACKER_STATE/tasks"; started=(); declare -A base_files=()
  run_for() { if [ "$1" = main ]; then echo "$RUN"; else echo "$RUN-${1//[^A-Za-z0-9._-]/-}"; fi; }
  for key in $(for k in "${!tstatus[@]}"; do case "${tstatus[$k]}" in todo|restart) echo "$k" ;; esac; done | sort -V); do
    [ $running -lt $MAX_RUNNING ] || { say "$MAX_RUNNING tasks running; the rest wait"; break; }
    body=$(t read "$key"); id=$(task_field id <<<"$body")
    [[ $id =~ ^[a-z0-9][a-z0-9._-]*$ ]] || { say "$key: no valid id: line, not run"; continue; }
    id=$(name "$key" "$id")
    if merged "$id" "$(base_of "${tstory[$key]}")"; then say "$key: $id is merged already, but the task is in todo; left alone"; continue; fi
    deps_ok "${tstory[$key]}" "$(task_field depends_on <<<"$body")" || continue
    base_ready "${tstory[$key]}" || continue
    touches=$(task_field touches <<<"$body"); clash=0
    for b in "${busy[@]}"; do overlaps "$touches" "$b" && { clash=1; break; }; done
    [ $clash = 0 ] || continue
    if git -C "$PRODUCT" show-ref -q --verify "refs/heads/$prefix$id" || [ -e "$PRODUCT-wt/$id" ]; then
      "$FACTORY_HOME/bin/cleanup" "$PRODUCT" "$id" || { say "$key: cleaning up the earlier attempt failed, not run"; continue; }
    fi
    f="$TRACKER_STATE/tasks/$id.md"
    # ticket: the task's key, for people (the pull request's title, bin/status); never its id
    { printf '%s\n\nticket: %s\n' "$body" "$key"; c=$(t comments "$key"); [ -z "$c" ] || printf '\n## Comments from the user\n\n%s\n' "$c"; } > "$f"
    dir_set "$key" run "$(run_for "$(base_of "${tstory[$key]}")")/$id"
    if [ "${tstatus[$key]}" = restart ]; then
      printf 'The run stopped without finishing (the factory machine restarted?); it runs again from its base branch.\n' | note "$key"
    else move "$key" in-progress || { say "$key: moving it failed, not run"; continue; }; fi
    started+=("$f"); base_files[$(base_of "${tstory[$key]}")]+="$f"$'\n'; busy+=("$touches"); running=$((running + 1)); tstatus[$key]=in-progress
  done
  for b in "${!base_files[@]}"; do
    r=$(run_for "$b")
    mapfile -t files < <(printf '%s' "${base_files[$b]}")
    FANOUT_RUN=$r detach "$r.lock" "$r.log" bash -c '"$@"; echo $? > "$FANOUT_RUN.exit"' fan-out \
      "$FACTORY_HOME/bin/fan-out" --base "$b" "$PRODUCT" "${files[@]}"
    say "started ${#files[@]} task(s) on $b, $r"
  done
fi

# 5. Each story in in-progress whose tasks are all done or canceled: done, or with story branches
# in review: the story's branch goes into main through a review you approve or close.
submit_story() {
  local s=$1 b=${sbase[$1]} rd wt url key; rd=$(story_rd "$s"); wt="$PRODUCT-wt/story-${s,,}"
  [ "$flag" != --no-forge ] || return 0
  git -C "$PRODUCT" show-ref -q --verify "refs/heads/$b" || { say "$s: no branch $b; its review is not opened"; return 0; }
  [ -d "$wt" ] || git -C "$PRODUCT" worktree add -q "$wt" "$b" || { say "$s: creating the worktree $wt failed"; return 0; }
  echo "$wt" > "$rd/worktree"
  printf '# %s\n\nticket: %s\n' "${stitle[$s]}" "$s" > "$rd/task.md"
  { printf '# %s\n\nThe story %s: its tasks, merged into `%s`.\n\n' "${stitle[$s]}" "$s" "$b"
    for key in $(printf '%s\n' "${!tstory[@]}" | sort -V); do
      [ "${tstory[$key]}" = "$s" ] && printf -- '- %s %s (%s)\n' "$key" "${ttitle[$key]}" "${tstatus[$key]}"
    done
  } > "$rd/REPORT.md"
  echo green > "$rd/status"; echo approve > "$rd/verdict"
  url=$("$FACTORY_HOME/bin/forge" review "$PRODUCT" "$rd") || { say "$s: opening its review failed"; return 0; }
  printf 'Every task is merged into `%s`. Ready for your review into main: %s\n' "$b" \
    "${url:-run \`bin/start bin/review\` in the product repo}" | note "$s"
  move "$s" in-review
}
for s in "${!sstatus[@]}"; do
  [ "${sstatus[$s]}" = in-progress ] || continue
  n=0; open=0
  for key in "${!tstory[@]}"; do
    [ "${tstory[$key]}" = "$s" ] || continue
    n=$((n + 1)); case "${tstatus[$key]}" in done|canceled) ;; *) open=1 ;; esac
  done
  [ $n -gt 0 ] && [ $open = 0 ] || continue
  if [ -n "${sbase[$s]:-}" ]; then submit_story "$s"; else move "$s" done; fi
done

for s in "${!sstatus[@]}"; do
  [ "${sstatus[$s]}" = in-review ] && [ -n "${sbase[$s]:-}" ] || continue
  rd=$(story_rd "$s")
  if merged "story-${s,,}" main; then move "$s" done; continue; fi
  [ "$flag" != --no-forge ] && [ -f "$rd/worktree" ] || continue
  [ "$("$FACTORY_HOME/bin/forge" status "$PRODUCT" "$rd" 2>/dev/null || echo error)" = closed ] || continue
  git -C "$PRODUCT" worktree remove --force "$PRODUCT-wt/story-${s,,}" 2>/dev/null || true
  rm -f "$rd/worktree" "$rd/status"
  printf 'The review of the story was closed without a merge. Comment what to fix, then move the story to todo: it is planned again, its done tasks are kept, and the new tasks run on `%s`.\n' "${sbase[$s]}" | note "$s"
  move "$s" blocked
done
exit 0
