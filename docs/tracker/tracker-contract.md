# Tracker contract

What every `trackers/<name>/` must provide. A tracker is an issue tracker that holds a product's
stories and tasks, so that you drive the factory by moving cards on its board instead of talking
to an orchestrator session. Forges wrap git hosts; trackers wrap issue trackers. The design is in
`docs/how-to/building-the-factory.md`, Module 11.

A tracker is optional. Without one (`tracker=none`, the default) specs and task files live in the
product's `docs/specs/` and you run the spec, plan and orchestrate skills yourself, as before.
With one, **the tracker is the source of truth** for stories and tasks: nothing is kept in both
places, and nothing is synced between them.

Everything specific to one tracker (its CLI, API, URLs, auth checks, how it stores a body) lives
only in `trackers/<name>/`. The rest of the factory calls a tracker through `bin/tracker` and
works unchanged with every tracker.

| Step | What |
|---|---|
| 1 | How a tracker is chosen and called |
| 2 | The board: statuses and levels |
| 3 | Who moves what |
| 4 | The six scripts |
| 5 | Items: keys, bodies, comments |
| 6 | State |
| 7 | Rules |
| 8 | Check |

---

## Step 1. How a tracker is chosen and called

A product names its tracker in `factory.properties` (product contract, Step 6), next to its forge:

```properties
tracker=linear              # none | files | <name of a trackers/ directory>
tracker.project=ENG         # where new items go: the team, project, board or repository
tracker.labels.all=factory:shop   # the stories the factory takes carry every one (Step 2)
tracker.labels.any=backend,api    # ... and at least one of these; empty: any story
tracker.assignee=me               # ... and are assigned to this person; empty: anyone
```

`bin/tracker` reads the file from `main`, or from `<product-dir>-factory/` when `main` has none
(product contract, "Where the files live"), with the same parser as `bin/forge`
(`bin/lib/properties.sh`): it never sources it, reads only the `tracker` keys, and checks each
against its own pattern: `tracker` is lowercase letters, digits and `-`, and `tracker.project`
letters, digits, `.`, `_`, `-` and `/` (`owner/repo`); `tracker.labels.all` and
`tracker.labels.any` comma-separated labels of letters, digits, `:`, `.`, `_`, `/`, `-` and inner
spaces; `tracker.assignee` letters, digits, `@`, `.`, `_`, `+` and `-`. Keys only one tracker uses, such as
`tracker.parent-type`, are checked by that tracker. Any other value, or an unknown tracker, stops
it. The
file never holds credentials; how this machine signs in to the tracker belongs to the machine
(factory contract).

```
bin/tracker name    <product-dir>                     the tracker's name
bin/tracker <op>    <product-dir> [args...]           runs trackers/<name>/<op>.sh
bin/tracker publish <product-dir> <story> <dir>       factory side: writes a plan's tasks (Step 4)
bin/tracker sync    <product-dir>                     factory side: one pass over the board (Module 11; `bin/sync` runs it)
```

For a tracker operation it exports `FACTORY_HOME`, `PRODUCT`, `TRACKER_PROJECT`,
`TRACKER_LABELS_ALL`, `TRACKER_LABELS_ANY`, `TRACKER_ASSIGNEE` (Step 2) and `TRACKER_STATE` (the product's state directory, Step 6), and runs the script with the operation's
arguments. `publish` and `sync` are the factory's own code, written once on top of the six
scripts; no tracker implements them.

## Step 2. The board: statuses and levels

**Two levels.** A *story* is a parent item: its body is the spec. A *task* is a child of a story:
its body is a task file. The tracker uses its own parent/child link (a sub-issue, a sub-task, a
story under an epic, an issue in a project). Where the tracker has issue types, `tracker.parent-type` and
`tracker.child-type` in `factory.properties` name them; each tracker documents its defaults.
Deeper hierarchies are not part of the contract.

**Which items are the product's.** Three keys of `factory.properties`, each product's own, choose
them; everything else on the board doesn't exist for the factory:

| Key | Exported as | A story the factory takes | A task |
|---|---|---|---|
| `tracker.labels.all` | `TRACKER_LABELS_ALL` | carries every one of these labels | carries every one of them too; the factory puts them on every item it creates |
| `tracker.labels.any` | `TRACKER_LABELS_ANY` | carries at least one of these (empty: no condition) | not checked |
| `tracker.assignee` | `TRACKER_ASSIGNEE` | is assigned to this person (empty: no condition) | not checked |

The lists are comma-separated, exported without spaces around the commas; labels compare
case-insensitively. A tracker with labels requires `tracker.labels.all`: it is what scopes the
product, so give every product a label of its own (`factory:shop`). Several products can then
share a team or board, a story can carry several products' labels, and each product sees only its
own tasks under it. What an assignee looks like (a login, an email, `me`) is the tracker's to
define and check. A tracker that has no labels or assignees (`files`: its board holds one
product, so every item on it is the product's) ignores the keys. You hand a story to the
factory by making it match; it then stays the factory's only while it matches: one you unlabel or
reassign is no longer seen, its running tasks are no longer moved on the board, and it never
reaches `done`. You create the labels once in the tracker; the factory never creates labels.

**Eight statuses.** The board's statuses carry these names, compared case-insensitively with a
space and a `-` counted as equal (`In progress` is `in-progress`). There is no mapping config: you
name the board's columns this way when you set it up.

| Status | Story | Task |
|---|---|---|
| `open` | written, waiting for your approval | n/a |
| `todo` | approved: the factory plans it | waiting to run |
| `refined` | planned: its tasks wait for your approval | n/a |
| `in-progress` | tasks approved: the factory runs them | running, or being reworked |
| `blocked` | the planner has a question | the factory needs a decision (comment says what) |
| `in-review` | with story branches: every task is merged into the story's branch, and its review into `main` waits for you | its review (pull request) waits for you |
| `done` | every task is done or canceled; with story branches, the story's branch is merged into `main` | merged into its base (`main`, or its story's branch) |
| `canceled` | abandoned | removed by a re-plan, or abandoned by you |

`canceled` is usually not a column: it is the tracker's closed or canceled state.
`items.sh` reports any status outside these eight as `other`, and the factory ignores such items.

## Step 3. Who moves what

The factory acts when an item enters a status, and moves items only along the transitions below.
It never moves an item back after you moved it. Whether a task is merged is decided by git (its
base, the branch it was created from, `main` today, has a commit whose subject starts with
`factory: <name>`, the task's name of Step 5), not by its status, so a card dragged to `done` by
hand starts nothing. A `depends_on` task is met when it is merged into the depending task's base.

```
Story:  open ─you─▶ todo ─factory: plan─▶ refined ─you─▶ in-progress ─factory─▶ done
                     ▲  │                   │                │
                     │  └─factory─▶ blocked │                └─factory─▶ in-review ─you merge─▶ done
                     └──you (answer)──┘  ▲  │                  (story branches)  │
                     ▲──you (comments)───┼──┘                                    │
                                         └──────── review closed without a merge ┘

Task:   todo ─factory─▶ in-progress ─factory─▶ in-review ─you merge─▶ done (set by the factory)
          ▲                 │   ▲                  │
          │                 ▼   └─changes requested┘
          └──you (answer)── blocked ◀── review closed without a merge
```

Story:

| Transition | Who | What happens |
|---|---|---|
| `open` → `todo` | you | the factory plans the story: `refined`, or `blocked` with the questions as a comment |
| `blocked` → `todo` | you, after answering in comments | it plans again, with your comments |
| `refined` → `todo` | you, after commenting on the story or its tasks | it plans again: updates the tasks by id, adds new ones, drops removed ones |
| `refined` → `in-progress` | you | it starts the tasks |
| `in-progress` → `done` | the factory | when every task is `done` or `canceled` (without story branches) |
| `in-progress` → `in-review` | the factory | with story branches, when every task is `done` or `canceled`: it opens the review of the story's branch into `main`; the comment links it |
| `in-review` → `done` | the factory | you merged the story's review (`main` has its commit) |
| `in-review` → `blocked` | the factory | you closed the story's review; its branch stays |
| `blocked` → `todo`, `done` → `todo` | you, after commenting | it plans again, unless a task is `in-progress` or `in-review`: `done` tasks are kept, never canceled, and the new tasks run on the story's branch |

Task (only while its story is `in-progress`):

| Transition | Who | What happens |
|---|---|---|
| `todo` → `in-progress` | the factory | when every `depends_on` is merged, no running task's `touches` overlap, and fewer than 3 tasks of the product run |
| `in-progress` → `in-review` | the factory | green, approved by the AI reviewer, submitted to the forge; the comment links the review |
| `in-progress` → `blocked` | the factory | red, changes-needed after the last round, a failed review, or open questions; the comment has the summary |
| `blocked` → `todo` | you, after editing the task or answering in comments | it runs again from its base, with your comments since the block; the earlier attempt is kept as `abandoned.patch` |
| `in-review` → `in-progress` | the factory | you requested changes in the review: rework |
| `in-review` → `done` | the factory | you merged the review |
| `in-review` → `blocked` | the factory | you closed the review without merging |

**Story branches.** With `story.branch.enable=true` in `factory.properties` (product contract,
Step 6), the factory creates a story's branch, `<story.branch.prefix><key, lowercased>`
(`factory/ta-12`), from `main` when the story moves to `in-progress`, publishes it (the forge's
`push.sh`), and bases each of the story's tasks on it: a task branches from it, its review is
into it, and its `depends_on` count once they are merged into it. A story branch that falls
behind `main` is yours to resolve; the factory never rebases or merges `main` into it. The
story's review is yours alone: approve it, or close it and re-plan the story; remarks on it
start nothing, since it has no implementer. Without story branches every task is based on `main`.

Code remarks go in the forge's review, never in tracker comments: the forge already routes them to
the implementer (forge contract), and two channels would need rules about which one wins.

## Step 4. The six scripts

| Script | Does | Prints | Exit |
|---|---|---|---|
| `items.sh [<story>]` | Lists the stories that match Step 2's keys, or one story's tasks that carry `TRACKER_LABELS_ALL` | one line per item, tab-separated: `key`, `status` (Step 2), `title` | 0, or 1 with the reason on stderr |
| `read.sh <key>` | Gets an item's body | the body as Markdown, each line as `write.sh` or you wrote it (Step 5) | 0, or 1 |
| `write.sh <key>\|- <story>\|- <title>` | Creates the item (key `-`) or replaces its title and body; the body comes on stdin. A new item gets the labels of `TRACKER_LABELS_ALL` and goes to `tracker.project`; a new story starts in `open`, a new task in `todo`; `<story>` makes it that story's child. Updating doesn't change the status or the labels | the item's key | 0, or 1 |
| `move.sh <key> <status>` | Sets the status, `canceled` included | nothing | 0, or 1 |
| `comment.sh <key>` | Posts the Markdown on stdin as a comment, with the line `🏭 factory` before it | nothing | 0, or 1 |
| `comments.sh <key>` | Takes the comments not taken yet, except the factory's own, oldest first, and records them as taken | each as `**<author>**, <time>:` then its body, or nothing | 0, or 1 |

`bin/tracker publish <product-dir> <story> <dir>` writes a plan, the `*.md` files in `<dir>`, one
task per file:

1. It checks every file first, and writes nothing if one fails: each has an `id:` (lowercase
   letters, digits, `.`, `_`, `-`), no two share one, and a `story:` line, if there is one, names
   `<story>`.
2. For each file, `write.sh` with the key of the story's task that has that `id:`, else `-`. The
   title is the file's first `# ` heading, else its id.
3. `move.sh canceled` for each of the story's tasks whose id isn't in `<dir>`.

Canceled tasks are never matched, so a task the plan brings back is created again. A task without
an `id:` line (one you made by hand) is left alone, with a warning. It prints one line per task:
key, id, and `created`, `updated` or `canceled`. Running it twice changes nothing the second time.

## Step 5. Items: keys, bodies, comments

- **Keys.** `items.sh` and `write.sh` print a key that is safe in a git branch name after
  lowercasing: letters, digits and `-` only. A tracker converts its own (GitHub's `#42` → `42`) and
  accepts the converted form back in every script.
- **Task ids and names.** A task's `id:` is a short name the planner chooses, unique among its
  story's tasks (`csv-export`): `depends_on` and a re-plan's matching use it, so it exists before
  the task is created in the tracker. When the board starts a task, the factory names it
  `<key, lowercased>-<id>` (`ta-13-csv-export`), unique across stories because the key is. The
  name is the task's id everywhere outside the tracker: its branch (`<task.branch.prefix><name>`,
  `factory/task/ta-13-csv-export`), run dir, worktree and the subject of its commit on its base. The
  branch carries the task's own key, so a tracker that links pull requests by the keys in branch
  names links the task, not its story. The copy a task runs from also gets a line `ticket: <key>`,
  and the GitHub forge titles the pull request `factory: <name> (<key>)`; `bin/status` shows it
  too.
- **Bodies are Markdown for people and models.** A story's body is the spec; a task's body is
  the task, written like `templates/task.md` (a reference, not a format). The tracker may
  reformat a body (escape characters, change list markers, add blank lines, put the title above it
  as a heading), as long as each line
  stays a line: `read.sh` never joins lines.
- **A task's fields** are lines of their own, each starting with its key, in any order:

  ```
  id: csv-export
  story: NTG-5
  depends_on: deps, NTG-4
  touches: src/reports/, src/api/export.ts
  ```

  The factory takes the first line starting with each key. A list is comma-separated, `[ ]`
  around it optional, and empty for none. A backslash before punctuation is dropped (`\[`, `\*`:
  Markdown escapes a tracker's editor adds). `depends_on` lists ids of the same story's tasks (met when that
  task is merged), or story keys (met when the story is `done`); a task of another story is
  depended on through its story, and `bin/tracker publish` refuses a plan that names one. Everything else in the body is free text. The tracker never parses fields; it
  may mirror `depends_on` as its own "blocked by" links for display, and the field line wins.
- **Editing.** You may edit a task's body in the tracker while its story is `refined`, or while
  the task is `todo` or `blocked`. A running task works from the copy the factory took when it
  started (`runs/<timestamp>/<id>.md`), so an edit then counts only after the task is `blocked`
  and you move it to `todo`.
- **The factory's comments** start with the line `🏭 factory`, so you and a model can tell them
  from yours at a glance, and `comments.sh` skips every comment whose first line is that.
  Nothing else is marked: a body is whatever is in it now, whoever wrote it.

## Step 6. State

A tracker keeps what it needs between calls in `$TRACKER_STATE/<key>`, `name=value` lines, through
`kv_get <file> <name>` and `kv_set <file> <name> <value>` in `bin/lib/state.sh` (the forges'
state helper uses them too). `$TRACKER_STATE` is
`runs/tracker/<product>/`, outside the product repo. Keys in use:

| Key | Meaning |
|---|---|
| `comments` | the newest comment taken, so `comments.sh` gives each comment once |
| `plan` | a story's latest plan run dir, relative to `runs/` (`bin/tracker sync`) |
| `run` | a task's latest run dir, relative to `runs/` (`bin/tracker sync`) |

The keys a tracker uses and the factory's (`plan`, `run`) share the files, so a tracker never
names a key `plan` or `run`. Because the state is on this
machine, **one factory instance syncs a product's board.** A second machine would plan and run
the same items again; the forge's rule that `submit.sh` refuses a branch someone else pushed is
the backstop, not a way to share a board.

## Step 7. Rules

- **Everything runs on the host**, with the host's sign-in: the tracker's CLI login, or its token
  in the factory's secrets file (factory contract, Step 6). A tracker token is never in
  `config/sandbox-env`. Agents never call the tracker: the planner writes files, and
  `bin/tracker publish` writes them to the tracker.
- **A CLI or a REST/GraphQL API, not MCP.** These are fixed steps; through MCP each would be a
  model call, configured per harness, with the tracker's write access handed to an agent.
- **Idempotent.** Writes go by key, `publish` matches tasks by id, comments are taken once, so a
  second `sync` with nothing new on the board does nothing.
- **Triggers only wake the factory.** You, a timer or a webhook can start `bin/sync`, which runs it;
  `sync` reads the board's real state and never a webhook's payload. A lost or repeated event
  costs nothing. `sync` holds a lock per product, so two wake-ups can't run it twice at once.
- **Only the transitions of Step 3.** The factory never moves an item along any other transition,
  and never deletes one.

## Step 8. Check

With a throwaway product and project, and the tracker's CLI or API replaced by a stub that keeps
items in files and logs its calls:

1. `bin/tracker name` reads `factory.properties` from `main`, else from `<product-dir>-factory/`, ignores keys it doesn't use, and
   stops on an unknown tracker.
2. `write.sh -` creates an item and prints its key; `write.sh <key>` updates it without changing
   its status; `read.sh` returns the body with every line kept as a line, and a task's field
   lines read back to the same values.
3. `items.sh` maps the board's statuses to Step 2's names, and gives `other` for any other one;
   it lists only the stories that carry every label of `tracker.labels.all`, one of
   `tracker.labels.any` and the assignee `tracker.assignee`, and only the tasks that carry
   `tracker.labels.all`; `write.sh -` puts `tracker.labels.all` on what it creates; a tracker
   without labels ignores the keys.
4. `comments.sh` gives a new comment once, never the factory's own; a second call prints nothing.
5. `bin/tracker publish` twice: the second run changes nothing; with a task removed from the plan,
   that task is `canceled`.
6. `bin/tracker sync` with stubbed agents takes a story from `todo` to `done` through each
   transition of Step 3, and a second `sync` after each step does nothing.
7. Then once against the real tracker, with a test project.
