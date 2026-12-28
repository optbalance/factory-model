# Forge contract

What every `forges/<name>/` must provide. A forge is where you review a finished task and merge
it: `local` (your terminal, through `bin/review`) or a git host such as GitHub. `harnesses/`
wraps harnesses; `forges/` wraps git hosts. The design is in `docs/how-to/building-the-factory.md`,
Module 10.

Everything specific to one forge (its CLI, API, URLs, auth checks) lives only in
`forges/<name>/`. The rest of the factory calls a forge through `bin/forge` and works unchanged
with every forge.

| Step | What |
|---|---|
| 1 | How a forge is chosen and called |
| 2 | The seven scripts |
| 3 | State |
| 4 | Rules |
| 5 | Check |

---

## Step 1. How a forge is chosen and called

A product names its forge in `factory.properties`, committed on `main` or in
`<product-dir>-factory/` (product contract, Step 6). Without the file the forge is `local`:

```properties
forge=github          # local | github
forge.remote=origin   # the remote submit pushes to (not used by local)
```

`bin/forge` reads it from `main`, so a branch can't change where its own review goes. It parses
the file and never sources it (`bin/lib/properties.sh`): `key=value` lines, comments and blank
lines. It reads only its own keys and ignores the others, so other modules add keys without
changing it. `forge` must be lowercase letters, digits and `-`, `forge.remote` letters, digits,
`.`, `_` and `-`; any other value, or an unknown forge, stops it. The file never holds
credentials or machine paths; how this machine signs in to the forge belongs to the machine
(factory contract).

```
bin/forge name   <product-dir>                    the forge's name
bin/forge remote <product-dir>                    the remote it pushes to
bin/forge <op>   <product-dir> <task-run-dir>     runs forges/<name>/<op>.sh
```

For an operation it exports `FACTORY_HOME`, `PRODUCT`, `RUNDIR` (the task's run dir),
`FORGE_REMOTE`, `FORGE_BRANCH` (the task's branch) and `FORGE_BASE` (its base: the branch it was
created from and goes into, `main` unless the factory based it on another), and runs the script with
`<product-dir> <task-run-dir>` as arguments. The task id is the run dir's basename, the branch is
`<prefix><id>`, the prefix being the product's `task.branch.prefix` (product contract, Step 6;
`factory/task/` by default, so `factory/task/<id>`), and the worktree's path is in `$RUNDIR/worktree`. A
forge never builds the branch's name itself, and reviews, rebases and merges against `FORGE_BASE`,
never a branch it names itself. `forges/state.sh` also sets `base`. `forges/state.sh` sets `id`, `branch` and `wt`, and gives `state_get`,
`state_set` and `die`.

## Step 2. The seven scripts

| Script | Does | Prints | Exit |
|---|---|---|---|
| `submit.sh` | Makes a green, approved task reviewable (after a rework, any green task: you reviewed it before, so you decide even if the AI reviewer objects). Idempotent: after a rework it runs again and updates the review | the review's URL, or nothing | 0, or 1 with the reason on stderr |
| `push.sh` | Publishes `FORGE_BRANCH` as it is, with no review and no rebase, once: the factory runs it when it creates a story's branch, so the story's task reviews have a target on the remote. Refuses a branch another machine pushed. Idempotent | nothing | 0, or 1 with the reason on stderr |
| `review.sh` | Opens the review of `FORGE_BRANCH` into `FORGE_BASE` as the branch already is (published by `push.sh`, moved by the forge's merges of task reviews), or updates it; reopens it if you closed it. Never pushes or rebases: the factory runs it for a story whose tasks are all merged, and a story branch behind `main` is yours to resolve | the review's URL, or nothing | 0, or 1 with the reason on stderr |
| `status.sh` | Asks where the review stands | one of `unsubmitted`, `pending`, `changes-requested`, `approved`, `merged`, `closed` | 0 |
| `remarks.sh` | Takes the remarks not taken yet, and records them as taken | the remarks as Markdown, or nothing | 0 |
| `merge.sh` | Merges an approved task into its base | nothing | 0; 1 on a conflict (nothing merged); 3 when the forge merges in its own UI |
| `discard.sh` | Frees a closed task's id for a re-queue: removes what `submit.sh` published (the remote branch), but only if it's still what this run pushed. Idempotent | what it removed, or nothing | 0, or 1 with the reason on stderr |

`status.sh` values:

| Value | Means | `bin/review sync` does |
|---|---|---|
| `unsubmitted` | Not ready for your review: still running, red, or not approved by the AI reviewer | nothing |
| `pending` | Waiting for you | nothing |
| `changes-requested` | You asked for changes, and their remarks haven't been taken yet | `bin/rework`; for a story's review, nothing: it has no implementer, so approve it or close it |
| `approved` | You approved, not merged yet | nothing |
| `merged` | In its base (on the forge: the pull request is merged) | update the base, verify it, remove the worktree and branch |
| `closed` | You re-queued it, or closed the pull request | `discard.sh`, then leaves it to orchestrate; for a story's review, nothing (the board sync blocks the story) |

`remarks.sh` output is what the implementer reads: your words, with line comments as
`` `path:line`: comment ``. Remarks are a review that asks for changes (GitHub's "Request
changes"), from anyone, or a plain review (GitHub's "Comment") from the pull request's author:
the factory opens the pull request as you, and a forge may not let you request changes on your
own. Someone else's plain review, approvals and conversation comments are discussion, so they
never start an implementer.

`status.sh` reports on one task. Listing many is `bin/review status`'s job, so no forge
implements it.

## Step 3. State

A forge keeps what it needs between calls in `$RUNDIR/forge-state`, `key=value` lines, through
`state_get` and `state_set`. Keys in use:

| Key | Forge | Meaning |
|---|---|---|
| `decision` | local | `closed` after a re-queue or close in `bin/review`; `review.sh` empties it |
| `pushed` | github | the commit `submit.sh` last pushed; the lease for the next push, and for `discard.sh`, which empties it |
| `published` | github | the commit `push.sh` published; `discard.sh` never removes such a branch |
| `pr`, `url` | github | the pull request |
| `remarks` | github | the newest review whose remarks were taken |
| `answered` | github | how many `user-review-<n>.md` the pull request has been told about |

`bin/collect` and `bin/review status` show `url` when it's there.

A run dir is a task's (`runs/<timestamp>/<id>/`) or a story's (`runs/story/<product>/story-<key>/`).
A story's run dir has the files `branch` (the story's branch, which becomes `FORGE_BRANCH`),
`base` (`main`) and `story` (its key), and gets `worktree`, `task.md`, `REPORT.md`, `status` and
`verdict` when its review opens, so a forge treats it like a task's.

The local forge also reads `$RUNDIR/remarks.pending.md`, which `bin/review` writes when you type
remarks.

## Step 4. Rules

- **Push only `FORGE_BRANCH`, and only with an explicit lease**
  (`--force-with-lease=refs/heads/<branch>:<last pushed>`, empty the first time). Never push
  `FORGE_BASE` or any other branch: a review's target moves only by the forge's merges.
- **Never push or delete another machine's branch.** If the remote already has the task's branch
  and `forge-state` has no `pushed`, someone else runs a task with this id: `submit.sh` refuses.
  `discard.sh` deletes with the same lease, so a branch someone else pushed to stays.
- **Never include unpushed commits from the base.** A review against the remote's base would
  show them; `submit.sh` refuses until the base is pushed.
- **Remarks count once.** After `remarks.sh` takes them, `status.sh` no longer says
  `changes-requested` for them.
- **Everything runs on the host**, with the host's sign-in. A forge token is never in
  `config/sandbox-env`, and agents can't push (the `git push` guard).
- **A CLI or a REST API, not MCP.** These are fixed steps; through MCP each would be a model
  call, configured per harness, with the forge's write access handed to an agent.

## Step 5. Check

With a throwaway product whose remote is a local bare repo (`git config
url.<bare-repo>.insteadOf <forge URL>`), and the forge's CLI replaced by a stub that logs its
calls:

1. `bin/forge name` reads `factory.properties` from `main`, else from `<product-dir>-factory/`, ignores keys it doesn't use, and stops
   on an unknown forge.
2. `submit.sh` pushes and opens the review; a second call updates it; a branch someone else
   pushed is refused; unpushed commits on the base are refused; a task based on another branch
   than `main` is reviewed and merged against it.
3. `status.sh` gives `changes-requested` once per request, and not for discussion (someone
   else's plain review); `remarks.sh` prints the remarks, then nothing.
4. `bin/review sync` reworks, then on `merged` updates the base, verifies it and removes the
   worktree and branch.
5. On `closed`, `bin/review sync` runs `discard.sh`; a re-queued run of the same id can then
   submit again.
6. `push.sh` publishes a branch once and refuses one another machine pushed; `review.sh` opens a
   review of it into `main` without pushing, reopens it after a close, and `discard.sh` leaves it.
7. Then once against the real forge, with a test repository.
