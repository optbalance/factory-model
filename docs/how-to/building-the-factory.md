# Building the Factory: A Hands-On Course

A practical path from "one agent, steered by hand" to "a factory that builds my product."
It skips what you already know (context files, skills, the basics of worktrees, delegating to
sub-agents) and focuses on the parts that turn those pieces into a system.

The factory is **independent of any harness or LLM provider**. It is one factory with one thin
harness directory per harness in `harnesses/<name>/`, not one factory per harness. This course covers four:

| Harness | Why use it | Models |
|---|---|---|
| **Pi** (first) | Minimal, scriptable, works with many providers | Almost any |
| **Claude Code** | Hooks map 1:1 onto the guard scripts; the only legitimate way to use a Claude subscription (see `cost-strategy.md`) | Anthropic |
| **Codex** | A second model family, useful for the reviewer role | OpenAI |
| **Antigravity CLI (`agy`)** | A third model family; replaces Gemini CLI (it migrates Gemini CLI config) | Gemini. With a Google account plan, also some Claude and GPT-OSS models. With an API key (what workers use), Gemini only |

`config/routing.json` picks the harness per role, so you can mix them, for example an
implementer on Claude Code and a reviewer on Codex.

Each module has a **goal**, what to **build**, the **harness-specific steps** (Pi, Claude Code,
Codex, Antigravity), how to **try it** on the real product, and a **done when** check. This course
explains how to build the factory; to run it, use the short references `docs/factory/factory-contract.md`
(what the machine needs) and `docs/factory/operating-the-factory.md` (which command for which job);
what every harness must do is in `docs/harness/harness-contract.md`. The neutral part is
done once. The harness-specific steps are done for each harness you use. Start with Pi, and add
the others once Module 3 passes. Don't move to the next module until you pass the check.

> Harnesses evolve quickly. Check every command here against your installed version:
> - Pi: its docs as of September 2026 (`pi --help` and the `earendil-works/pi` repo).
> - Claude Code: v2.1.288 (`claude --help`, `/hooks`, `claude plugin --help`).
> - Codex: the `codex exec` and hooks docs as of October 2026 (`codex exec --help`). Codex
>   wasn't installed when this was written, so its steps are untested.
> - Antigravity CLI: checked on 2026-10-08 against the official pages at `antigravity.google/docs/`
>   (`cli/install`, `cli/headless`, `cli/reference`, `cli/troubleshooting`, `hooks`, `permissions`,
>   `plugins`, `skills`, `rules`, `models`, `settings`). Only commands and keys from those pages are
>   used. `agy` wasn't installed when this was written, so its steps are untested. Where the docs
>   leave behavior open, the step is marked **test this**.

---

## Design rules

1. **Neutral core, thin harness layers.** Anything that describes *how work is done* is plain files:
   Markdown, shell scripts and JSON. Skills, roles, task templates, guards, the verify contract
   and the orchestration scripts belong to the core. Only `harnesses/<harness>/` knows harness-specific
   flags and APIs.
2. **Scripts control the flow, models make judgments.** Batching, worktrees, verification,
   commits, retries and routing are deterministic code. Models write specs, plans, code and
   reviews, and triage reports.
3. **Gates live outside the harness.** "Done" means `scripts/verify` passed, checked by the
   runner *after* the agent exits. That works the same for every harness and model.
4. **Route models by role.** Every agent call names a *role*, such as planner, implementer or reviewer.
   A config file maps each role to a harness and model. Changing a model is a one-line config
   change that you can measure.
5. **Isolation is the security boundary.** Pi doesn't ask for approval before tool calls (by
   design). Claude Code, Codex and Antigravity do, but inside the factory their approvals are
   turned off (`bypassPermissions` / `--dangerously-bypass-approvals-and-sandbox` /
   `--dangerously-skip-permissions`), because nobody is there to answer them. Every worker command runs through `bin/sandbox`, which can
   use Docker (the default), Podman, bubblewrap or nothing. Guards are defense in depth.

---

## The architecture: factory ≠ product

The factory and the product are **two separate repos** with a clear contract between them.

| | `factory-model` (this repo) | `<product>` (your project) |
|---|---|---|
| Holds | *How* work gets done: skills, roles, guards, routing, runner scripts, harness integrations, run logs | *What* is being built: code, tests, product docs, specs |
| Knowledge | Process knowledge, the same for any project | Domain knowledge, specific to this project |
| Git history | Changes to the factory | Changes to the product |

**The contract** (what the factory expects from any product):

1. `AGENTS.md` at the product root: domain knowledge, layout, conventions. It's the most widely
   supported context-file name, so interactive sessions in the product pick it up. Factory runs
   don't rely on that: `bin/agent-run` reads it from `main` and passes it to every role (Module 3).
2. `scripts/verify`: **one** command that exits `0` when the code is healthy (build, lint,
   types, tests). The factory only ever calls this command.
3. `docs/specs/`: where specs and task files live.
4. `toolchain.Containerfile`: the image the product builds and tests in (JDK and Gradle, Node,
   Go…). The factory never installs a product's toolchain itself. It builds its own layers on top
   of this image (Module 2). The image holds every dependency `main` declares, so verify runs
   offline. Tasks never change dependencies: those changes land on `main` first (Module 4).

**How they connect:**

```
~/factory-model/          ← core + harnesses + logs
~/projects/<product>/     ← the product
~/projects/<product>-wt/  ← worktrees for parallel workers (outside the product repo)
```

---

## Module 0: Scaffold the factory

**Goal:** the neutral core layout, plus `harnesses/<harness>/` for each harness you use.

**Build:**

```
factory-model/
├── AGENTS.md                  # how to work ON the factory itself
├── package.json               # makes this repo a Pi package (Pi harness manifest only)
├── config/
│   ├── routing.json           # role → harness + model
│   ├── routing.<name>.json    # alternative routings (e.g. routing.claude.json), copied over routing.json or passed to bin/eval
│   └── sandbox-env            # env vars allowed into the sandbox
├── sandbox/
│   └── Containerfile          # factory base layer of the worker image, FROM a product's toolchain image
├── roles/                     # role prompts for headless roles: implementer.md, reviewer.md, scout.md, planner.md
├── skills/                    # Agent Skills (SKILL.md): spec, plan, orchestrate, retro
├── guards/                    # neutral guard scripts + their tests
├── bin/                       # start, sandbox, build-worker, agent-run, run-task, fan-out, collect, metrics, forge, tracker, rework, review, eval, check-product, check-factory
│   └── lib/                   # helpers the scripts source: env.sh (secrets), product.sh (where a product's files are), properties.sh (factory.properties), state.sh (state files), lock.sh (is a run alive), task.sh (task fields), tracker/ (publish, plan, sync)
├── harnesses/
│   ├── pi/
│   │   ├── Containerfile      # Pi layer of the worker image
│   │   ├── run.sh             # translates agent-run → pi CLI
│   │   └── extensions/
│   │       └── factory-guards.ts
│   ├── claude/
│   │   ├── Containerfile      # Claude Code layer of the worker image
│   │   ├── run.sh             # translates agent-run → claude -p
│   │   └── plugin/            # Claude Code plugin: factory skills + guard hooks
│   │       ├── .claude-plugin/plugin.json
│   │       ├── skills -> ../../../skills
│   │       └── hooks/{hooks.json,guard.sh}
│   ├── codex/
│   │   ├── Containerfile      # Codex layer of the worker image
│   │   ├── run.sh             # translates agent-run → codex exec
│   │   ├── config.toml        # base config copied into each run's CODEX_HOME
│   │   ├── hooks.json
│   │   └── guard.sh
│   └── agy/
│       ├── Containerfile      # Antigravity layer of the worker image
│       ├── run.sh             # translates agent-run → agy -p
│       ├── settings.full.json, settings.read-only.json
│       └── plugin/            # Antigravity plugin: factory skills + guard hook
│           ├── plugin.json
│           ├── skills -> ../../../skills
│           ├── hooks.json
│           └── guard.sh
├── forges/                    # where tasks are reviewed and merged (Module 10)
│   ├── state.sh               # per-task forge state, sourced by the forge scripts
│   ├── local/                 # submit.sh, status.sh, remarks.sh, merge.sh, discard.sh: review in bin/review
│   └── github/                # the same four, through the gh CLI; lib.sh
├── trackers/                  # where stories and tasks live, optional (Module 11)
│   └── linear/                # the six scripts through Linear's GraphQL API, stories as top-level issues, tasks as their sub-issues; lib.sh
├── templates/                 # task.md, product AGENTS.md, verify, toolchain.Containerfile (examples, copied by hand)
├── runs/                      # run logs (gitignored)
└── docs/
    ├── how-to/
    │   ├── from-conductor-to-orchestrator.md
    │   ├── building-the-factory.md
    │   ├── how-the-factory-works.md   # diagrams: directories, hosts and sandboxes, story → merge
    │   └── cost-strategy.md
    ├── factory/
    │   ├── factory-contract.md     # what the machine must provide (tools, sandbox, secrets)
    │   └── operating-the-factory.md # which command for which job
    ├── harness/
    │   └── harness-contract.md     # what every harnesses/<harness>/ must provide
    ├── forge/
    │   └── forge-contract.md       # what every forges/<forge>/ must provide
    └── factory-log.md
```

`bin/check-factory` checks this layout and creates anything missing (directories empty, files
empty). For `harnesses/` it only checks the directory itself, because its content depends on which
harnesses you use. It skips `docs/`, which is documentation, not structure. It prints `All good, structure complete`, or the list of what it created.

Add `FACTORY_HOME` to your shell profile, because the guards need it in every harness:

```bash
echo 'export FACTORY_HOME=~/factory-model' >> ~/.bashrc
```

Factory `AGENTS.md`: keep it short. Describe the layout and the design rules above, and add one rule:
*product-specific knowledge never goes here, and harness-specific code only goes in `harnesses/`.*

### Harness-specific steps

**Pi:**

1. Install Pi and sign in to at least **two providers**, so model routing is real from the first day:
   ```bash
   npm install -g --ignore-scripts @earendil-works/pi-coding-agent
   pi            # then /login, once per provider (or set API keys as environment variables)
   pi --list-models
   ```
2. `package.json` exposes the neutral skills and the Pi guard extension as a Pi package:
   ```json
   {
     "name": "factory-model",
     "private": true,
     "pi": {
       "extensions": ["./harnesses/pi/extensions/factory-guards.ts"],
       "skills": ["./skills"]
     }
   }
   ```
3. For interactive sessions, install the package globally so it doesn't touch the product repo:
   `pi install ~/factory-model`.

**Claude Code:**

1. Install it (the native installer from the Claude Code docs, or
   `npm install -g @anthropic-ai/claude-code`) and sign in with `claude` → `/login`.
2. Create the plugin that carries the factory into Claude Code. It's the counterpart of Pi's
   `package.json`:
   ```bash
   mkdir -p harnesses/claude/plugin/{.claude-plugin,hooks}
   ln -s ../../../skills harnesses/claude/plugin/skills      # the neutral skills, not a copy
   ```
   `harnesses/claude/plugin/.claude-plugin/plugin.json`:
   ```json
   { "name": "factory", "version": "0.1.0", "description": "Factory skills and guards" }
   ```
   The hooks are added in Module 2.
3. For interactive sessions, load the plugin per session so nothing is written to the product
   repo:
   ```bash
   claude --plugin-dir ~/factory-model/harnesses/claude/plugin
   ```
   Start sessions this way when you want the factory's skills and guards. Skills then appear
   namespaced, as `/factory:spec`, `/factory:plan` and so on. Plain `claude` stays unchanged.
   Headless workers get the same flag from `harnesses/claude/run.sh`. From Module 4 on, factory
   sessions start it through `bin/start`.

   Optional, for convenience: save the command as an alias in your shell profile. It's yours, not
   part of the factory; nothing in the factory uses it:
   ```bash
   echo "alias claude-factory='claude --plugin-dir ~/factory-model/harnesses/claude/plugin'" >> ~/.bashrc
   ```
4. Claude Code only runs Anthropic models. Your second provider for routing comes from Pi or Codex.

**Codex:**

1. Install it (`npm install -g @openai/codex`) and sign in with `codex login`, or use an API key.
2. Create `harnesses/codex/config.toml`, the base config every run starts from:
   ```toml
   # copied into each run's CODEX_HOME by harnesses/codex/run.sh
   [features]
   hooks = true
   ```
3. For interactive sessions, link the neutral skills into Codex's skills folder (one level deep):
   ```bash
   mkdir -p ~/.codex/skills
   for s in ~/factory-model/skills/*/; do ln -sfn "$s" ~/.codex/skills/; done
   ```
   If your Codex version ignores symlinked skills, copy them instead and re-copy after changes.
4. Codex only runs OpenAI models (plus local models with `--oss`).

**Antigravity (`agy`):**

1. Install it with the official installer, which puts the binary at `~/.local/bin/agy`:
   `curl -fsSL https://antigravity.google/cli/install.sh | bash`. Then run `agy` and sign in
   in the browser, and list the model slugs with `agy models`.
2. Create the plugin that carries the factory into `agy`. It works like the Claude Code plugin:
   ```bash
   mkdir -p harnesses/agy/plugin
   ln -s ../../../skills harnesses/agy/plugin/skills       # the neutral skills, not a copy
   ```
   `harnesses/agy/plugin/plugin.json`:
   ```json
   { "name": "factory", "description": "Factory skills and guards" }
   ```
   `name` is required (letters, digits, `-` and `_`). The published schema allows no other
   fields, so don't add `version`. The docs also suggest a `$schema` key for editor autocomplete.
   Leave it out: its URL (`https://antigravity.google/schemas/v1/plugin.json`) returned 404 on
   2026-10-08, and the same schema's `additionalProperties: false` doesn't allow `$schema`
   itself. The hook is added in Module 2.
3. For interactive sessions, install the plugin from its local directory:
   ```bash
   agy plugin install ~/factory-model/harnesses/agy/plugin
   agy plugin list                     # factory should be listed, with its skills
   ```
   Don't use `agy plugin link`. It works on plugin *marketplaces* (it needs a marketplace name
   and a target) and doesn't link a local folder.
4. `install` copies the plugin into `~/.gemini/antigravity-cli/plugins/factory/`, so reinstall
   after every change to the factory's skills or hooks:
   `agy plugin uninstall factory && agy plugin install ~/factory-model/harnesses/agy/plugin`.
   **Test this:** whether the copy follows the relative `skills` symlink. If `agy plugin list`
   shows no skills, install from a resolved copy instead:
   `cp -rL ~/factory-model/harnesses/agy/plugin /tmp/factory-plugin && agy plugin install /tmp/factory-plugin`.
5. Models depend on how you sign in. A Google account plan offers Gemini plus some Claude and
   GPT-OSS models (see the `models` page). An API key, which the sandboxed workers use
   (Module 2), gives Gemini only.

**Done when:** `runs/` is in `.gitignore`, and for each harness you use, its skills show up in an
interactive session (`pi list`, `/factory:` completion in Claude Code, `/skills` in Codex, `/` in
`agy`), and
across all of them you have models from at least two providers (`pi --list-models` alone is
enough when Pi is your only harness).

---

## Module 1: Make the product agent-ready

**Goal:** the product meets the contract. This is the step people skip, and it's the one that
decides how much autonomy you can safely give later.

**Build (in the product repo):**

1. `scripts/verify`: a fast, non-interactive health check. Make it quiet on success and specific on
   failure, because agents read its output. Aim for under 2 minutes. If the full suite is slow, add
   `scripts/verify --quick`.
2. `AGENTS.md`: architecture in about 10 lines, where things live, how to run and test,
   conventions, and "never touch" areas. Keep it under about 150 lines and link to deeper docs
   instead of pasting them. Write it for *any* model. Don't include tricks for one provider.
3. `docs/specs/`: an empty folder for now. Git doesn't track empty folders, so commit a
   `docs/specs/.gitkeep`.
4. `toolchain.Containerfile`: the image that `scripts/verify` and the agents' build and test
   commands run in. If the product already has a CI or dev-container image, this file can be a
   single `FROM` line that points at it. Its requirements are in the product contract (Step 5).

Commit them on `main`. `fan-out` creates worktrees from `main`, so agents only see what's
committed there.

What each file must do, and why, is in `docs/product/product-contract.md`: that's the one place
to look when you plug in a product. This module shows the templates.

The templates below are **examples, not requirements**. Copy them to `factory-model/templates/`
(`verify`, `AGENTS.md`, `toolchain.Containerfile`) as a starting point for new products,
and adapt them to each product. The factory only depends on the contract: `scripts/verify` exists,
runs without prompts, and exits `0` when the code is healthy, `toolchain.Containerfile` builds an
image it can run in. `bin/check-product` (below) checks exactly that.

#### Template: `scripts/verify`

Shown for a Node project. Replace the `step` lines with your stack's commands (`cargo`, `go`,
`pytest`, `mvn`, …); the rest stays the same.

```bash
#!/usr/bin/env bash
# scripts/verify: the product's one health check. Exit 0 = healthy.
# usage: scripts/verify [--quick]
# Runs non-interactively and offline: the factory runs it in a sandbox with no network.
set -uo pipefail
cd "$(dirname "$0")/.."
export CI=true                     # most tools then skip prompts, colors and watch mode
quick=0; [ "${1:-}" = --quick ] && quick=1
log=$(mktemp); trap 'rm -f "$log"' EXIT

# step <name> <command...>: one line on success; on failure, the command and the end of its
# output, then stop. One failure at a time keeps the output short enough for an agent to act on.
step() {
  local name=$1; shift
  if "$@" >"$log" 2>&1; then
    echo "ok    $name"
  else
    echo "FAIL  $name: $*"
    tail -n 50 "$log"
    exit 1
  fi
}

# A fresh worktree has no installed dependencies, and verify can't download them.
[ -d node_modules ] || { echo "FAIL  dependencies: node_modules is missing. Run 'npm ci' first (needs network)."; exit 1; }

step lint       npm run --silent lint
step typecheck  npm run --silent typecheck
if [ "$quick" = 1 ]; then
  step "unit tests" npm run --silent test:unit
else
  step tests      npm test --silent
fi
echo "verify: all checks passed"
```

```bash
chmod +x scripts/verify && git add scripts/verify     # git records the executable bit
```

#### Template: `AGENTS.md`

Replace everything in `<angle brackets>`. Delete sections that don't apply rather than leaving
them empty.

````markdown
# <Product name>

<One sentence: what the product does and for whom.>

## Architecture

<About 10 lines: the main parts, how a request or job flows through them, where state lives,
and which external services it talks to.>

## Layout

- `src/<area>/`: <what lives here>
- `tests/`: <unit vs. integration tests, file naming>
- `scripts/verify`: the health check (see "Definition of done")
- `docs/specs/`: specs and task files

## Commands

- Install dependencies: `<npm ci>` (needs network)
- Run locally: `<npm run dev>`
- Check everything: `scripts/verify`. While iterating: `scripts/verify --quick`.

## Definition of done

Work is done only when `scripts/verify` exits 0. Never weaken, skip or delete tests to make it
pass. If a test is wrong, say so in your report instead of changing it.

## Conventions

- <Language and framework versions; style rules the linter doesn't enforce>
- <Error handling, logging, naming>
- <How tests are written: where they live, what they mock, what they don't>

## Never touch

- <Generated or vendored code: `src/generated/`, `vendor/`>
- <Applied database migrations; add a new migration instead>
- <Public API contracts, unless the task's spec says so>

## More docs

- `<docs/architecture.md>`: <when to read it>
````

#### Template: `toolchain.Containerfile`

Shown for a Node project, to match the verify template. Replace the base image and packages with
your stack's.

```dockerfile
# toolchain.Containerfile: the image the product builds and tests in.
# The factory builds it from main, with the repo root as build context, and adds its layers on top.
FROM docker.io/library/node:22-bookworm-slim
# + system packages the build or tests need, for example:
# RUN apt-get update && apt-get install -y --no-install-recommends python3 make g++ \
#  && rm -rf /var/lib/apt/lists/*
# + if the build tool downloads dependencies outside the worktree (Gradle, Maven, Cargo, Go…):
#   point its cache at a fixed path with ENV and pre-fetch everything main declares into it.
#   Node needs neither: node_modules is in the worktree.
```

The image's requirements, where to point each build tool's cache, and a Gradle example that
pre-fetches `main`'s dependencies are in `docs/product/product-contract.md`, Step 5. In short:
Debian or Ubuntu, usable by any user, caches at fixed paths, and complete offline for `main`.
Tasks never change dependencies, so the image is the only place a dependency outside the worktree
can come from.

#### Factory script: `bin/check-product`

This lives in the **factory**, not in the product. It checks a product against the contract the
way the runner sees it: from what's committed on `main`. With `--run`, it also runs
`scripts/verify` exactly as `bin/run-task` does, in a fresh worktree, sandboxed and offline. That
needs `bin/sandbox` and the product's worker image from Module 2, so use `--run` once that module
is done.

```bash
#!/usr/bin/env bash
# usage: check-product [--run] <product-dir>
# Checks that a product meets the factory contract, as committed on main (fan-out creates
# worktrees from main). --run also runs scripts/verify the way run-task does: in a fresh
# worktree, through bin/sandbox, with no network.
set -euo pipefail
FACTORY_HOME="$(cd "$(dirname "$0")/.." && pwd)"; export FACTORY_HOME
run=0; if [ "${1:-}" = --run ]; then run=1; shift; fi
[ $# -eq 1 ] || { echo "usage: check-product [--run] <product-dir>" >&2; exit 2; }
p="$(cd "$1" && pwd)"
fails=0
ok()   { echo "ok    $*"; }
warn() { echo "warn  $*"; }
fail() { echo "FAIL  $*"; fails=$((fails + 1)); }

git -C "$p" rev-parse -q --verify "main^{commit}" >/dev/null 2>&1 \
  || { fail "$p is not a git repo with a 'main' branch"; exit 1; }

# AGENTS.md
if git -C "$p" cat-file -e main:AGENTS.md 2>/dev/null; then
  n=$(git -C "$p" show main:AGENTS.md | wc -l)
  if [ "$n" -le 150 ]; then ok "AGENTS.md ($n lines)"
  else warn "AGENTS.md has $n lines; aim for under ~150 and link to deeper docs"; fi
else
  fail "AGENTS.md is not committed on main"
fi

# scripts/verify: committed and executable (git mode 100755)
mode=$(git -C "$p" ls-tree main scripts/verify | cut -d' ' -f1)
case "$mode" in
  100755) ok "scripts/verify is committed and executable" ;;
  100644) fail "scripts/verify is not executable: chmod +x scripts/verify && git add scripts/verify, then commit" ;;
  "")     fail "scripts/verify is not committed on main" ;;
  *)      fail "scripts/verify has git mode $mode; it must be a regular executable file" ;;
esac

# docs/specs/
if git -C "$p" cat-file -e main:docs/specs 2>/dev/null; then ok "docs/specs/ exists"
else warn "docs/specs/ is not committed on main (add docs/specs/.gitkeep)"; fi

# toolchain.Containerfile: the base of the worker image (not used by the bwrap and none backends)
if git -C "$p" cat-file -e main:toolchain.Containerfile 2>/dev/null; then ok "toolchain.Containerfile exists"
else case "${SANDBOX:-docker}" in
  podman|docker) fail "toolchain.Containerfile is not committed on main; the worker image is built FROM it" ;;
  *)             warn "toolchain.Containerfile is not committed on main (only SANDBOX=podman|docker need it)" ;;
esac; fi

# --run: verify in a fresh, sandboxed, offline worktree
if [ "$run" = 1 ]; then
  if [ "$mode" != 100755 ]; then
    warn "skipping --run: scripts/verify is not runnable"
  else
    wt="${p}-wt/check-product-$$"
    rundir="$FACTORY_HOME/runs/check-product-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$rundir"
    trap 'git -C "$p" worktree remove --force "$wt" 2>/dev/null || true' EXIT
    git -C "$p" worktree add -q --detach "$wt" main
    start=$SECONDS
    if "$FACTORY_HOME/bin/sandbox" --net none "$wt" "$rundir" -- scripts/verify > "$rundir/verify.log" 2>&1; then
      ok "scripts/verify passed in a fresh offline worktree ($((SECONDS - start))s)"
    else
      fail "scripts/verify failed in a fresh offline worktree (full log: $rundir/verify.log):"
      tail -n 20 "$rundir/verify.log" | sed 's/^/      /'
    fi
    [ $((SECONDS - start)) -le 120 ] || warn "verify took over 2 minutes; consider scripts/verify --quick"
  fi
fi

if [ "$fails" -eq 0 ]; then echo "Product meets the factory contract."
else echo "$fails check(s) failed."; exit 1; fi
```

```bash
chmod +x bin/check-product
bin/check-product ~/projects/<product>          # static checks
bin/check-product --run ~/projects/<product>    # + verify, sandboxed and offline (after Module 2 and bin/build-worker)
```

`FAIL` lines break the runner; `warn` lines don't, but they cost you agent quality or convenience.
If `--run` fails only because dependencies are missing, that's also what the first verify in
`bin/run-task` sees: a fresh worktree has none, and verify runs offline. The implementer runs with
network access before verify, so it can install the ones that live in the worktree. The template's
message tells it how. Dependencies outside the worktree come with the toolchain image, so a
`--run` failure about them means the image doesn't pre-fetch everything `main` declares.

### Harness-specific steps

**Pi:**

1. Nothing to add. Pi loads `AGENTS.md` automatically in interactive sessions.
2. Try it: `pi --model <cheap-model>` in the product.

**Claude Code:**

1. Nothing to add. Claude Code (v2.1.277+) reads `AGENTS.md` when the product has no `CLAUDE.md`.
   You don't need a `CLAUDE.md`. If you keep one, make it a symlink to `AGENTS.md`: any other
   `CLAUDE.md` replaces `AGENTS.md` in your interactive sessions. Factory runs
   don't load either file themselves (`--setting-sources user` skips project instructions);
   `bin/agent-run` passes `AGENTS.md` explicitly (Module 3).
2. Try it: `claude --model sonnet` (or `haiku`) in the product.

**Codex:**

1. Nothing to add. Codex loads `AGENTS.md` automatically.
2. Try it: `codex -m <cheap-model>` in the product.

**Antigravity (`agy`):**

1. Nothing to add. `agy` loads `AGENTS.md` automatically. It also reads `GEMINI.md`, but don't
   add one, so there's only one source of truth. It also loads global rules from
   `~/.gemini/AGENTS.md` and `~/.gemini/GEMINI.md`. Factory runs use their own `HOME`, so your
   personal global rules don't leak into them.
2. Try it: `agy --model <flash-slug-from-agy-models>` in the product.

**Try it:** start a harness in the product with a *cheap* model and ask it: *"Break something
small, run scripts/verify, fix it, run verify again."* Then do the same with a model from the
other provider, through whichever harness serves it.

**Done when:** `bin/check-product` passes for the product, and cold-start agents from both
providers find, run and understand `scripts/verify` without you explaining anything.

---

## Module 2: Guardrails and sandbox

**Goal:** protection that doesn't depend on any one harness or isolation technology. You'll
use two layers:

1. **The sandbox (the boundary).** `bin/sandbox` runs a single command so it can only reach the
   worktree, its run directory, a read-only copy of the factory, and the environment variables
   you allow. It has no home directory, no SSH keys, no cloud or push credentials, and no other
   repos.
2. **Guards (defense in depth).** These are neutral scripts. Each takes an action, and if it
   refuses, it exits non-zero with a reason on stderr. The reason is written *for the model*.

### The sandbox wrapper

**What runs inside it:** every harness call (through `bin/agent-run`) and every
`scripts/verify` run, because verify executes code the agent wrote. **What stays on the host:**
you, the orchestrator, `fan-out`, `collect`, and the git commits the runner makes.

**What it runs in.** The agents build and test the product inside the sandbox, so the sandbox
needs the product's toolchain, the tools the factory core uses, and the harnesses. For the
container backends, the worker image is a stack of layers, each built `FROM` the one below it and
each owned by the part of the system it belongs to:

| Layer | Owner | Contents |
|---|---|---|
| Toolchain | Product: `toolchain.Containerfile` (contract item 4) | The OS and whatever the product needs to build and test |
| Base | Factory core: `sandbox/Containerfile` | git, jq, curl: what the agents, the hook wrappers and the installers need |
| One per harness | Harness: `harnesses/<harness>/Containerfile` | That harness and its runtime (Pi brings Node, Claude Code is a single binary) |

`bin/build-worker` stacks them into one worker image per product, `factory-worker-<product>`,
with only the harnesses you use. That's how a product gets plugged into the factory. The product
never mentions a harness, the core never names a product or a harness, and each harness's
install lives in its `harnesses/<harness>/`.

The order isn't arbitrary. A Containerfile has exactly one `FROM`, so the bottom layer has to be
the one that can't be installed onto something else: the product's, which brings the OS and a
toolchain that could be anything. The factory's layers install onto any Debian or Ubuntu base.
The factory's *code* (guards, roles, harnesses, routing) isn't in the image at all. `bin/sandbox`
mounts it read-only at run time, so changing a guard needs no rebuild.

**Backends**, chosen with `SANDBOX=`:

| `SANDBOX` | Isolation | When |
|---|---|---|
| `docker` (default) | Container | **The default.** Works on Linux, macOS and Windows |
| `podman` | Rootless container, no daemon | When you want rootless isolation without a daemon. Untested with this factory |
| `bwrap` | bubblewrap namespaces, no image | Fast and light. There's no image, so the host's `/usr` provides everything: the product's toolchain and the harness binaries (and Node, for Pi) must be installed system-wide, or listed in `SANDBOX_RO_PATHS` |
| `none` | Nothing | **Only** while developing the factory itself |

**Mount layout.** Paths are mounted at the **same absolute paths** inside the sandbox, so no
script has to translate paths:

| Path | Access | Why |
|---|---|---|
| `$FACTORY_HOME` | read-only | Agents can't change their own guards, roles or routing |
| worktree | read-write | The only code the agent may change |
| run directory | read-write | Briefs, logs, sessions, reports |
| repo's shared `.git` | read-only | Lets `git status` and `git diff` work inside the worktree, but not rewrite history |
| this worktree's own git dir | read-write | Its index and HEAD |

`config/sandbox-env` lists the **names** of the variables allowed in, one per line:

```
# provider keys the workers need, nothing else
ANTHROPIC_API_KEY
OPENAI_API_KEY
```

Inside the sandbox, no harness can see the sign-ins you made on the host, so workers
authenticate with variables from this list. Each harness adds its own names below. Don't add
npm, GitHub or cloud tokens here.

**Supplying the values.** The file holds names only, so it's committed. The values come from the
environment of whatever starts the factory scripts: your terminal, or the orchestrator session
you start from it, because each process passes its environment on to the ones it starts. The
factory never reads secret files itself. Keep the values in a file outside every repo that only
your user can read, and start the orchestrator through `bin/start`, which loads it:

```bash
install -m 600 /dev/null ~/.config/factory/env     # once; then add NAME=value lines with an editor
bin/start claude                                   # the orchestrator, or any command, with the values loaded
```

`bin/start` (set `FACTORY_ENV` to use another file):

```bash
#!/usr/bin/env bash
# usage: start <command> [args...]      e.g. bin/start claude
# Runs <command> (the orchestrator session, or a factory script) with the factory's secrets in its
# environment. Everything it starts inherits them, and bin/sandbox passes on the names listed in
# config/sandbox-env. Values: NAME=value lines in $FACTORY_ENV (default ~/.config/factory/env), mode 600.
set -euo pipefail
FACTORY_HOME="$(cd "$(dirname "$0")/.." && pwd)"; export FACTORY_HOME
envfile="${FACTORY_ENV:-$HOME/.config/factory/env}"
[ $# -ge 1 ] || { echo "usage: start <command> [args...]   e.g. start claude" >&2; exit 2; }
[ -r "$envfile" ] \
  || { echo "start: $envfile not found. Create it with mode 600 (docs/how-to/building-the-factory.md, Module 2)" >&2; exit 1; }
[ -z "$(find "$envfile" -perm /077)" ] \
  || echo "start: $envfile is readable by other users; run: chmod 600 $envfile" >&2
set -a; . "$envfile"; set +a
exec "$@"
```

Mode `600` keeps the values from other users, not from programs running as you: the orchestrator
session and anything else you start can read them. `bin/sandbox` warns on stderr about each
listed name that isn't set, so a missing key shows up before the harness fails to authenticate.
The setup steps, with the variable each harness needs, are in `docs/factory/factory-contract.md`
(Steps 5–6).

`bin/sandbox`:

```bash
#!/usr/bin/env bash
# usage: sandbox [--net open|none] [--job <name>] <workdir> <rundir> -- <command> [args...]
# Runs <command> in <workdir>, isolated per $SANDBOX (podman|docker|bwrap|none). --job names what
# runs (agent-run passes the role; default: the command's file name).
set -euo pipefail
FACTORY_HOME="${FACTORY_HOME:-$(cd "$(dirname "$0")/.." && pwd)}"; export FACTORY_HOME
mode="${SANDBOX:-docker}"
net=open; job=
while :; do case "$1" in --net) net=$2; shift 2 ;; --job) job=$2; shift 2 ;; *) break ;; esac; done
wt=$1; rundir=$2; shift 2; [ "$1" = -- ] && shift
job=${job:-$(basename "$1")}
mkdir -p "$rundir"                                   # created as you, not by the container engine
wt=$(realpath -ms "$wt"); rundir=$(realpath -ms "$rundir")   # mounts need absolute paths

# git metadata: shared repo read-only, this worktree's own git dir writable
common=$(git -C "$wt" rev-parse --path-format=absolute --git-common-dir)
own=$(git -C "$wt" rev-parse --path-format=absolute --git-dir)
# in a main checkout (not a worktree) they are the same .git; it is then mounted read-only only

# worker image: one per product, named after the product repo (see bin/build-worker)
product=$(basename "$(dirname "$common")"); product=${product,,}; product=${product//[^a-z0-9._-]/-}
image="${SANDBOX_IMAGE:-factory-worker-$product}"

# env allowlist: config/sandbox-env + what the factory scripts themselves need
# Values come from the environment, else from the factory's secrets file (bin/lib/env.sh).
. "$FACTORY_HOME/bin/lib/env.sh"
mapfile -t names < <(grep -Ev '^[[:space:]]*(#|$)' "$FACTORY_HOME/config/sandbox-env")
factory_env_load "${names[@]}"
for n in "${names[@]}"; do   # a warning, not an error: some names are optional (HTTPS_PROXY)
  [ -n "${!n:-}" ] || echo "sandbox: $n (config/sandbox-env) is set neither in the environment nor in $factory_env; the harness may fail to authenticate" >&2
done
names+=(FACTORY_HOME CONTINUE)

case "$mode" in
  none)
    cd "$wt"; exec "$@" ;;

  podman|docker)
    args=(run --rm -i -w "$wt" -e HOME=/tmp
          -v "$FACTORY_HOME:$FACTORY_HOME:ro" -v "$wt:$wt" -v "$rundir:$rundir"
          -v "$common:$common:ro")
    [ "$own" != "$common" ] && args+=(-v "$own:$own")
    [ "$net" = none ] && args+=(--network none)
    args+=(--user "$(id -u):$(id -g)")                              # files stay owned by you
    [ "$mode" = podman ] && args+=(--userns=keep-id)                 # rootless: map your ID to itself
    # what runs, for `$mode ps --filter label=factory.job`
    args+=(--label "factory.product=$product" --label "factory.job=$job"
           --label "factory.workdir=$wt" --label "factory.rundir=$rundir")
    for n in "${names[@]}"; do [ -n "${!n:-}" ] && args+=(-e "$n"); done
    exec "$mode" "${args[@]}" "$image" "$@" ;;

  bwrap)
    args=(--ro-bind /usr /usr --ro-bind /etc /etc
          --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64
          --proc /proc --dev /dev --tmpfs /tmp)
    for p in ${SANDBOX_RO_PATHS:-}; do args+=(--ro-bind "$p" "$p"); done   # e.g. a user-level Node install
    args+=(--ro-bind "$FACTORY_HOME" "$FACTORY_HOME" --bind "$wt" "$wt" --bind "$rundir" "$rundir"
           --ro-bind "$common" "$common"
           --unshare-all --die-with-parent --clearenv
           --setenv HOME /tmp --setenv PATH "$PATH" --chdir "$wt")
    [ "$own" != "$common" ] && args+=(--bind "$own" "$own")
    [ "$net" = open ] && args+=(--share-net)
    for n in "${names[@]}"; do [ -n "${!n:-}" ] && args+=(--setenv "$n" "${!n}"); done
    exec bwrap "${args[@]}" "$@" ;;

  *)
    echo "sandbox: unknown SANDBOX='$mode' (podman|docker|bwrap|none)" >&2; exit 2 ;;
esac
```

Mounts are applied in order, so the writable run directory (inside the factory's `runs/`) and the
worktree's own git dir end up writable even though their parent directories are mounted read-only.

The image name comes from the product repo's directory: a worktree's shared `.git` sits in the
product repo, so every worktree of `~/projects/shop` runs in `factory-worker-shop`. Set
`SANDBOX_IMAGE` to override it.

Each container carries labels saying what runs in it: the product, the job (the role, or
`verify`), the worktree and the run directory. `docker ps --filter label=factory.job --format
'{{.Label "factory.job"}} {{.RunningFor}} {{.Label "factory.rundir"}}'` lists what the factory is
running now. With `bwrap` and `none` there is no container, so no labels.

### The worker image

`sandbox/Containerfile`, the factory base layer:

```dockerfile
# Factory base layer: what the factory core needs in every worker (git for the agents, jq for the
# hook wrappers, curl for installers). Built FROM a product's toolchain image by bin/build-worker.
ARG BASE_IMAGE
FROM ${BASE_IMAGE}
USER root
RUN apt-get update \
 && apt-get install -y --no-install-recommends git jq ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*
ENTRYPOINT []
CMD ["bash"]
```

`USER root` is set for the installs in this layer and the harness layers above it, because the
toolchain image may switch to a non-root user. At run time, `bin/sandbox` picks the user anyway.
Clearing `ENTRYPOINT` lets the sandbox run its command directly.

Each harness adds a `harnesses/<harness>/Containerfile` with the same shape: `ARG BASE_IMAGE`,
`FROM ${BASE_IMAGE}`, then that harness's install. The harness-specific steps below give one per
harness. Pin the exact harness version in it, so every product's image runs the same harness.

`bin/build-worker` plugs a product into the factory:

```bash
#!/usr/bin/env bash
# usage: build-worker <product-dir> [harness...]
# Builds the worker image for one product, one layer at a time, each FROM the previous one:
#   toolchain   the product's toolchain.Containerfile, as committed on main
#   base        the factory base layer, sandbox/Containerfile
#   <harness>   harnesses/<harness>/Containerfile, for each harness named (default: those in config/routing.json)
# Layers are tagged factory-worker-<product>:<layer>; the last is also tagged :latest, which bin/sandbox runs.
set -euo pipefail
FACTORY_HOME="$(cd "$(dirname "$0")/.." && pwd)"
engine="${SANDBOX:-docker}"
case "$engine" in
  podman|docker) ;;
  *) echo "build-worker: SANDBOX=$engine uses no image" >&2; exit 2 ;;
esac
[ $# -ge 1 ] || { echo "usage: build-worker <product-dir> [harness...]" >&2; exit 2; }
p="$(cd "$1" && pwd)"; shift
product=$(basename "$p"); product=${product,,}; product=${product//[^a-z0-9._-]/-}   # as in bin/sandbox

harnesses=("$@")
routing="$FACTORY_HOME/config/routing.json"
if [ ${#harnesses[@]} -eq 0 ] && [ -s "$routing" ]; then
  mapfile -t harnesses < <(jq -r '[.roles[].harness] | unique[]' "$routing")
fi
[ ${#harnesses[@]} -gt 0 ] \
  || { echo "build-worker: name the harnesses, or list them in config/routing.json" >&2; exit 2; }
for h in "${harnesses[@]}"; do
  [ -f "$FACTORY_HOME/harnesses/$h/Containerfile" ] \
    || { echo "build-worker: harnesses/$h/Containerfile is missing" >&2; exit 2; }
done

# build from main, like fan-out: uncommitted changes never reach the image
src=$(mktemp -d); trap 'rm -rf "$src"' EXIT
git -C "$p" archive main | tar -x -C "$src"
[ -f "$src/toolchain.Containerfile" ] \
  || { echo "build-worker: toolchain.Containerfile is not committed on main in $p" >&2; exit 1; }

img="factory-worker-$product"
"$engine" build -t "$img:toolchain" -f "$src/toolchain.Containerfile" "$src"
prev=toolchain
for layer in base "${harnesses[@]}"; do
  if [ "$layer" = base ]; then dir="$FACTORY_HOME/sandbox"; else dir="$FACTORY_HOME/harnesses/$layer"; fi
  "$engine" build -t "$img:$layer" --build-arg BASE_IMAGE="$img:$prev" -f "$dir/Containerfile" "$dir"
  prev=$layer
done
"$engine" tag "$img:$prev" "$img:latest"
echo "Built $img: toolchain, base, ${harnesses[*]}"
```

```bash
chmod +x bin/build-worker
bin/build-worker ~/projects/<product> pi                    # Docker (the default), with the harnesses named
SANDBOX=podman bin/build-worker ~/projects/<product> pi     # Podman: same files, same syntax
bin/build-worker ~/projects/<product>                       # after Module 3: the harnesses in routing.json
```

`Containerfile` is the vendor-neutral name for a Dockerfile, with identical syntax. Docker only
looks for `Dockerfile` by default, which is why `bin/build-worker` passes `-f` explicitly.

**Rebuild** after the product changes `toolchain.Containerfile` (or the dependencies it
pre-fetches) on `main`, after you change the base layer or a harness version, and after
`config/routing.json` starts using another harness. Builds are cached, and a change only rebuilds
its own layer and the ones above it. `bin/fan-out` (Module 6) runs `build-worker` before every
batch, so the image always matches `main`. That's cheap when nothing changed. Before Module 6,
rebuild by hand. If the image is missing, the first sandbox call fails with an "image not found"
error.

**Network.** `--net none` cuts all network access. The runner uses it for `scripts/verify`, so tests can't
send data out. If your tests need a database, run it as a service the sandbox can reach, or add
a `SANDBOX_VERIFY_NET` option. Agent calls need access to the provider APIs, so they use `open`.
The next hardening step is to route agent traffic through a proxy that only allows
specific domains (your LLM providers and package registry). Put `HTTPS_PROXY` in `config/sandbox-env`
and put the container on a network where the proxy is the only way out.

**Try the sandbox before anything else.** Build the product's worker image with the harnesses
you'll use, create a scratch worktree and run the following. The first four commands should fail or show nothing sensitive,
and the last two should work:

```bash
bin/build-worker ~/projects/<product> pi
wt=~/projects/<product>-wt/sandbox-test; rd=/tmp/sbx; mkdir -p "$rd"
git -C ~/projects/<product> worktree add -q -b sandbox-test "$wt" main
bin/sandbox "$wt" "$rd" -- ls -la ~/.ssh                    # nothing there
bin/sandbox "$wt" "$rd" -- env                              # only allowlisted vars
bin/sandbox "$wt" "$rd" -- touch "$FACTORY_HOME/x"          # read-only → fails
bin/sandbox --net none "$wt" "$rd" -- curl -sSI https://example.com  # fails: "Could not resolve host"
bin/sandbox "$wt" "$rd" -- git -C "$wt" status              # works
bin/sandbox "$wt" "$rd" -- <build-tool> --version          # the product's toolchain (gradle, node, go…)
```

Run the same checks with `SANDBOX=bwrap` and compare.

### Neutral guard scripts

Each guard takes one argument, exits `0` to allow and `2` to block, and writes its reason to
stderr. The reason is written **for the model**: what is blocked, and what to do instead.

`guards/bash.sh` checks a command before it runs:

```bash
#!/usr/bin/env bash
# usage: bash.sh "<command>"   → exit 0 = allow, exit 2 = block (reason on stderr)
# Each reason is written for the model: what is blocked, and what to do instead.
cmd="$1"
block() { echo "Blocked by factory: $1" >&2; exit 2; }

# git push, also with options before the subcommand (git -C <dir> push)
if grep -Eq '(^|[^[:alnum:]_./-])git([[:space:]]+-[Cc][[:space:]]+[^[:space:]]+)*[[:space:]]+push\b' <<<"$cmd"; then
  block "don't push. The runner commits your work after verify passes, and a human merges it. Leave your changes in the worktree."
fi
# a download piped into a shell
if grep -Eq '\b(curl|wget)\b[^|]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z|da)?sh\b' <<<"$cmd"; then
  block "don't pipe a download into a shell. Tasks never install tools or dependencies: if one is missing, stop and say so under open questions in REPORT.md."
fi
# recursive delete of / or the home directory (paths inside the worktree are fine)
if grep -Eq '\brm[[:space:]]+([^;&|]*[[:space:]])?(-[[:alpha:]]*[rR][[:alpha:]]*|--recursive)\b[^;&|]*[[:space:]](/|~|\$HOME|\$\{HOME\})/?\*?([[:space:];&|]|$)' <<<"$cmd"; then
  block "don't delete / or the home directory. Delete only paths inside the worktree."
fi
exit 0
```

It blocks:

- **`git push`**, also with options before the subcommand (`git -C <dir> push`). The runner
  commits, and you merge.
- **A download piped into a shell** (`curl … | sh`). Tasks never install tools or dependencies.
- **A recursive delete of `/` or the home directory.** Paths inside the worktree are fine. Agents
  often use absolute paths, so the pattern must not block `rm -rf <worktree>/build`.

The patterns are deliberately narrow. A broad one (any `--force`, any `rm -rf /…`) blocks normal
work, and the model then wastes turns working around it. The sandbox is the boundary. Guards only
catch the obvious mistakes early, with a reason the model can follow.

`guards/files.sh` checks a path before the agent writes or edits it:

```bash
#!/usr/bin/env bash
# usage: files.sh "<path>"   → exit 0 = allow, exit 2 = block (reason on stderr)
# Checks a path an agent is about to write or edit, as given and with symlinks resolved. Relative
# paths are resolved against the current directory: the worktree, where the harness runs.
p="$1"
r=$(realpath -m -- "$p" 2>/dev/null || echo "$p")
block() { echo "Blocked by factory: $1" >&2; exit 2; }

for name in "${p##*/}" "${r##*/}"; do
  case "$name" in
    .env.example|.env.sample|.env.template) ;;
    .env|.env.*)
      block "don't write $p. Environment files hold secrets, and verify must not need one. Put example values in .env.example." ;;
    package-lock.json|npm-shrinkwrap.json|yarn.lock|pnpm-lock.yaml|bun.lock|bun.lockb|gradle.lockfile|*.lockfile|\
    Cargo.lock|go.sum|poetry.lock|Pipfile.lock|uv.lock|composer.lock|Gemfile.lock)
      block "don't edit $p by hand. Tasks never change dependencies: everything this task needs is already declared on main. If you need a change, stop and explain which one and why under open questions in REPORT.md." ;;
  esac
done

# harness config inside the worktree (the harness's own files under $HOME are fine)
harness='/(\.pi|\.claude|\.codex|\.agents|\.agent)/|/\.mcp\.json/$'
case "$r" in
  "$PWD"/*) [[ "/${r#"$PWD"/}/" =~ $harness ]] \
    && block "don't write harness config ($p). The factory configures the harness, and config in the worktree would change how later runs behave." ;;
esac
exit 0
```

It blocks:

- **`.env` files** (`.env`, `.env.local`, …). `.env.example`, `.env.sample` and `.env.template`
  are allowed, because they hold example values and a task that adds a setting should update them.
- **Hand edits of lockfiles** (`package-lock.json`, `yarn.lock`, `gradle.lockfile`, `Cargo.lock`…).
  Tasks never change dependencies (Module 3), so a task has no reason to edit one. The guard stops
  the most dangerous case early: a model writing lockfile text produces versions, hashes and
  download URLs that look right but aren't, in a diff too long for anyone to read. It only sees the
  agent's file-edit tools. A change made through a package manager is caught by the offline verify
  (Module 3), and the reviewer flags any lockfile change in the diff.
- **Harness config inside the worktree** (`.pi/`, `.claude/`, `.codex/`, `.agents/`, `.agent/`,
  `.mcp.json`). An agent that writes harness config could change how the next run behaves. The
  harness's own files under `$HOME` (for example Claude Code's plans) are outside the worktree and
  allowed.

It checks the path both as given and with symlinks resolved, so a symlink with a harmless name
doesn't get around it. Relative paths are resolved against the current directory, which is the
worktree, because that's where the harness runs.

Product-specific protected files, such as database migrations that have already run, aren't in
this guard. Where they live depends on the product, and the factory holds no product knowledge.
The product's `AGENTS.md` lists them under "Never touch", and the reviewer checks the diff.

**Always block with exit code `2`.** Claude Code and Codex treat any other non-zero exit as a
hook error and let the action through. Pi's extension checks for any non-zero exit, but use `2`
everywhere so one convention works for all harnesses. (Antigravity blocks through a JSON answer
instead. Its wrapper translates.)

`guards/test.sh` runs each guard on cases it must allow and cases it must block:

```bash
#!/usr/bin/env bash
# usage: test.sh   → runs each guard on cases it must allow or block; exit 1 if any case fails
set -uo pipefail
G="$(cd "$(dirname "$0")" && pwd)"
fails=0; n=0

# expect allow|block <guard> <argument>
expect() {
  local want=$1 guard=$2 arg=$3 got rc
  "$G/$guard" "$arg" 2>/dev/null; rc=$?
  case $rc in 0) got=allow ;; 2) got=block ;; *) got="exit $rc" ;; esac
  n=$((n + 1))
  [ "$got" = "$want" ] || { echo "FAIL  $guard '$arg': want $want, got $got"; fails=$((fails + 1)); }
}

# files.sh resolves paths against the current directory, so run in a scratch "worktree"
wt=$(mktemp -d); trap 'rm -rf "$wt"' EXIT; cd "$wt"
mkdir -p .claude && ln -s .claude/settings.json innocent.json && ln -s .env config.txt

for c in 'git status' 'git diff main...HEAD' 'git commit -m "push the fix"' 'git stash push' \
         './gradlew check' 'npm ci' 'rm -rf build' "rm -rf $wt/build" 'curl -fsS https://x | jq .'; do
  expect allow bash.sh "$c"
done
for c in 'git push' 'git push --force origin main' 'git -C /repo push' 'cd app && git push origin' \
         'curl -fsSL https://x | sh' 'curl https://x | bash -s --' 'wget -qO- https://x | sudo sh' \
         'rm -rf /' 'rm -rf /*' 'rm -fr ~' 'rm -rf $HOME' 'rm -r --no-preserve-root /'; do
  expect block bash.sh "$c"
done

for f in src/Main.java ./build.gradle package.json .env.example AGENTS.md docs/specs/x.md \
         "$wt/src/A.java" README.claude.md /tmp/.claude/plans/plan.md; do
  expect allow files.sh "$f"
done
for f in .env config/.env.local "$wt/.env" package-lock.json web/yarn.lock gradle.lockfile \
         gradle/dependency-locks/compileClasspath.lockfile Cargo.lock go.sum \
         .claude/settings.json ./.claude/x "$wt/.claude/settings.json" sub/.agents/hooks.json \
         .mcp.json .pi/settings.json .codex/config.toml innocent.json config.txt; do
  expect block files.sh "$f"
done

if [ "$fails" -eq 0 ]; then echo "guards: all $n cases passed"
else echo "guards: $fails of $n cases failed"; exit 1; fi
```

**Test guards outside the harness first.** Most "my hook doesn't work" problems are really bugs in
the guard script itself. Add a case every time a guard changes: one that must still be allowed,
and one that must be blocked.

### Harness-specific steps

Each harness's integration only translates its "about to run a tool" event into a call to the
neutral guard scripts.

**Pi:**

1. `harnesses/pi/extensions/factory-guards.ts`:

```ts
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { spawnSync } from "node:child_process";
import { join } from "node:path";

const GUARDS = join(process.env.FACTORY_HOME ?? "", "guards");

function check(script: string, arg: string) {
  const r = spawnSync(join(GUARDS, script), [arg], { encoding: "utf8" });
  if (r.status === 0) return undefined;
  return { block: true, reason: r.stderr.trim() || `Blocked by factory guard ${script}` };
}

export default function (pi: ExtensionAPI) {
  pi.on("tool_call", async (event) => {
    if (event.toolName === "bash") return check("bash.sh", event.input?.command ?? "");
    if (event.toolName === "edit" || event.toolName === "write")
      return check("files.sh", event.input?.path ?? ""); // Pi's edit and write tools take `path`
  });
}
```

2. `harnesses/pi/Containerfile`, the Pi layer of the worker image. Pi is a Node program, so the
   layer brings the factory's own Node. It keeps that Node off the `PATH`, so it never replaces a
   Node the product uses, and a product in another language doesn't get one. A small launcher runs
   Pi on it:
   ```dockerfile
   # Pi harness layer: Pi on the factory's own Node. Built FROM the factory base layer by bin/build-worker.
   ARG BASE_IMAGE
   FROM docker.io/library/node:22-bookworm-slim AS node
   FROM ${BASE_IMAGE}
   # The factory's Node lives off the PATH, so it never replaces a Node the product uses.
   COPY --from=node /usr/local/bin/node /opt/factory/node/bin/node
   COPY --from=node /usr/local/lib/node_modules/npm /opt/factory/node/lib/node_modules/npm
   RUN ln -sf ../lib/node_modules/npm/bin/npm-cli.js /opt/factory/node/bin/npm \
    && PATH=/opt/factory/node/bin:$PATH npm install -g --ignore-scripts @earendil-works/pi-coding-agent@<pinned-version> \
    && printf '#!/bin/sh\nexec /opt/factory/node/bin/node %s "$@"\n' "$(readlink -f /opt/factory/node/bin/pi)" > /usr/local/bin/pi \
    && chmod +x /usr/local/bin/pi
   ```
3. For `SANDBOX=bwrap`, add your Node install to `SANDBOX_RO_PATHS` if it isn't system-wide
   (for example, an nvm directory).
4. Try it inside the sandbox:
   `bin/sandbox "$wt" "$rd" -- pi --no-extensions -e "$FACTORY_HOME/harnesses/pi/extensions/factory-guards.ts"`.

**Claude Code:**

1. `harnesses/claude/plugin/hooks/guard.sh`, a `PreToolUse` hook. Claude Code passes the tool call
   as JSON on stdin. Exit `2` blocks the call, and stderr is shown to the model:
   ```bash
   #!/usr/bin/env bash
   # PreToolUse hook: JSON on stdin → neutral guard. Exit 2 blocks; stderr goes to the model.
   # The plugin lives in the factory, so FACTORY_HOME is known even if the shell doesn't export it.
   FACTORY_HOME="${FACTORY_HOME:-$(cd "$(dirname "$(readlink -f "$0")")/../../../.." && pwd)}"; export FACTORY_HOME
   [ -x "$FACTORY_HOME/guards/bash.sh" ] \
     || { echo "Blocked by factory: guards not found in $FACTORY_HOME; nothing runs unguarded" >&2; exit 2; }
   in=$(cat)
   case "$(jq -r .tool_name <<<"$in")" in
     Bash) exec "$FACTORY_HOME/guards/bash.sh" "$(jq -r '.tool_input.command // ""' <<<"$in")" ;;
     Edit|Write|MultiEdit|NotebookEdit)
       exec "$FACTORY_HOME/guards/files.sh" \
            "$(jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' <<<"$in")" ;;
   esac
   exit 0
   ```
2. `harnesses/claude/plugin/hooks/hooks.json` registers it:
   ```json
   {
     "hooks": {
       "PreToolUse": [
         { "matcher": "Bash|Edit|Write|MultiEdit|NotebookEdit",
           "hooks": [{ "type": "command", "command": "\"${CLAUDE_PLUGIN_ROOT}/hooks/guard.sh\"" }] }
       ]
     }
   }
   ```
   Because the hooks ship in the plugin, they run in every session that loads it, both
   interactive and headless.
3. `harnesses/claude/Containerfile`, the Claude Code layer. The npm package is a single native
   binary, so the layer copies that binary out of a throwaway stage. npm only serves as the pinned
   download, and the worker gets no Node:
   ```dockerfile
   # Claude Code harness layer: the native binary only, no Node at run time. Built FROM the factory
   # base layer by bin/build-worker. npm is only the pinned download, in a throwaway stage.
   ARG BASE_IMAGE
   FROM docker.io/library/node:22-bookworm-slim AS claude
   RUN npm install -g @anthropic-ai/claude-code@<pinned-version>
   FROM ${BASE_IMAGE}
   COPY --from=claude /usr/local/lib/node_modules/@anthropic-ai/claude-code/bin/claude.exe /usr/local/bin/claude
   ENV DISABLE_AUTOUPDATER=1
   ```
   `DISABLE_AUTOUPDATER` keeps the version you pinned. The updater couldn't replace a binary owned
   by root inside the sandbox anyway.
4. `config/sandbox-env`: `ANTHROPIC_API_KEY` for API billing, or `CLAUDE_CODE_OAUTH_TOKEN` for a
   subscription (create it on the host with `claude setup-token`). If both are set, the API key
   wins.
5. For `SANDBOX=bwrap` with the native installer, add `~/.local/bin` and `~/.local/share/claude`
   to `SANDBOX_RO_PATHS`.
6. Try it inside the sandbox:
   `bin/sandbox "$wt" "$rd" -- claude --plugin-dir "$FACTORY_HOME/harnesses/claude/plugin" --setting-sources user`.
   Check with `/hooks` that the guard is registered.

**Codex:**

1. `harnesses/codex/guard.sh`, a `PreToolUse` hook. File edits arrive as an `apply_patch` call
   whose `tool_input.command` is the patch text, so the wrapper pulls the paths out of it:
   ```bash
   #!/usr/bin/env bash
   # PreToolUse hook: JSON on stdin → neutral guards. Exit 2 blocks; stderr goes to the model.
   in=$(cat)
   cmd=$(jq -r '.tool_input.command // ""' <<<"$in")
   case "$(jq -r .tool_name <<<"$in")" in
     Bash) exec "$FACTORY_HOME/guards/bash.sh" "$cmd" ;;
     apply_patch)
       grep -oP '^\*\*\* (Add|Update|Delete) File: \K.*|^\*\*\* Move to: \K.*' <<<"$cmd" |
         while read -r path; do "$FACTORY_HOME/guards/files.sh" "$path" || exit 2; done ;;
   esac
   ```
2. `harnesses/codex/hooks.json` registers it:
   ```json
   {
     "hooks": {
       "PreToolUse": [
         { "matcher": "Bash|apply_patch|Edit|Write",
           "hooks": [{ "type": "command", "command": "$FACTORY_HOME/harnesses/codex/guard.sh" }] }
       ]
     }
   }
   ```
   `harnesses/codex/run.sh` copies it into each run's `CODEX_HOME` (Module 3). For interactive use, copy it to
   `~/.codex/hooks.json` and approve it with `/hooks`: Codex only runs hooks you've trusted.
3. `harnesses/codex/Containerfile`, the Codex layer. Its launcher is a Node script, so it brings the
   factory's Node the same way the Pi layer does. Both copy the same files from the same image, so
   using both harnesses is fine:
   ```dockerfile
   # Codex harness layer: Codex on the factory's own Node. Built FROM the factory base layer by bin/build-worker.
   ARG BASE_IMAGE
   FROM docker.io/library/node:22-bookworm-slim AS node
   FROM ${BASE_IMAGE}
   COPY --from=node /usr/local/bin/node /opt/factory/node/bin/node
   COPY --from=node /usr/local/lib/node_modules/npm /opt/factory/node/lib/node_modules/npm
   RUN ln -sf ../lib/node_modules/npm/bin/npm-cli.js /opt/factory/node/bin/npm \
    && PATH=/opt/factory/node/bin:$PATH npm install -g @openai/codex@<pinned-version> \
    && printf '#!/bin/sh\nexec /opt/factory/node/bin/node %s "$@"\n' "$(readlink -f /opt/factory/node/bin/codex)" > /usr/local/bin/codex \
    && chmod +x /usr/local/bin/codex
   ```
4. `config/sandbox-env`: `CODEX_API_KEY`, which `codex exec` reads. A ChatGPT sign-in lives in
   `~/.codex/auth.json` on the host. Copying it into the sandbox exposes a long-lived token, so
   prefer an API key for workers.
5. **Codex has its own OS sandbox, and it may not work nested inside Podman or bubblewrap.**
   `bin/sandbox` is the boundary, so turning Codex's sandbox off is acceptable (Module 3 shows how).
6. Try it inside the sandbox:
   `bin/sandbox "$wt" "$rd" -- env CODEX_HOME="$rd/codex" codex --dangerously-bypass-hook-trust`,
   after copying `config.toml` and `hooks.json` into `$rd/codex`.

**Antigravity (`agy`):**

1. `harnesses/agy/plugin/guard.sh`, a `PreToolUse` hook. `agy` passes camelCase JSON on stdin,
   with the tool in `toolCall.name` and its arguments in `toolCall.args`. **It blocks through a
   JSON decision on stdout, not through an exit code**, so this wrapper converts the guard's
   result:
   ```bash
   #!/usr/bin/env bash
   # PreToolUse hook: JSON on stdin → neutral guard → {"decision":"deny"} on stdout to block.
   in=$(cat)
   case "$(jq -r .toolCall.name <<<"$in")" in
     run_command) g=bash.sh;  arg=$(jq -r '.toolCall.args.CommandLine // ""' <<<"$in") ;;
     write_to_file|replace_file_content|multi_replace_file_content)
                  g=files.sh; arg=$(jq -r '.toolCall.args.TargetFile // ""' <<<"$in") ;;
     *) exit 0 ;;
   esac
   if reason=$("$FACTORY_HOME/guards/$g" "$arg" 2>&1 >/dev/null); then
     echo '{"decision": "ask"}'             # guard has no objection: defer to agy's normal permissions
   else
     jq -nc --arg r "${reason:-Blocked by factory guard $g}" '{decision: "deny", reason: $r}'
   fi
   exit 0
   ```
   `decision` is a required output field. When the guard allows, the wrapper answers `ask`, which
   hands the call back to the normal permission rules. It doesn't answer `allow`, which "automatically
   allows the tool execution" and could get around a read-only role's deny list (Module 3). The
   wrapper also **fails closed**: if a guard crashes with any non-zero exit, the call is denied.
   That's the opposite of the exit-code harnesses.
2. `harnesses/agy/plugin/hooks.json` registers it:
   ```json
   {
     "factory-guards": {
       "PreToolUse": [
         { "matcher": "run_command|write_to_file|replace_file_content|multi_replace_file_content",
           "hooks": [{ "type": "command", "command": "$FACTORY_HOME/harnesses/agy/plugin/guard.sh", "timeout": 10 }] }
       ]
     }
   }
   ```
3. `harnesses/agy/Containerfile`, the Antigravity layer. The installer writes to `~/.local/bin` of
   the build user (root), so the layer moves the binary onto the system `PATH`:
   ```dockerfile
   # Antigravity harness layer. Built FROM the factory base layer by bin/build-worker.
   ARG BASE_IMAGE
   FROM ${BASE_IMAGE}
   RUN curl -fsSL https://antigravity.google/cli/install.sh | bash -s -- --skip-path --skip-aliases \
    && mv /root/.local/bin/agy /usr/local/bin/agy
   ENV AGY_CLI_DISABLE_AUTO_UPDATE=true
   ```
   The installer has no version option, so the image's version is whatever was current when you
   built it. Rebuild on purpose, not by accident. `agy` has a background self-updater, so turn it
   off (`AGY_CLI_DISABLE_AUTO_UPDATE`). It couldn't write to a read-only binary inside the sandbox
   anyway.
4. Authentication: headless runs normally reuse the sign-in stored in the OS keyring, and there's
   no keyring inside the sandbox. Workers therefore use a Gemini API key, which needs **two**
   things:
   - `GEMINI_API_KEY` in `config/sandbox-env`. `agy` reads only this variable, never
     `GOOGLE_API_KEY` or `.env` files.
   - `"modelProvider": "gemini"` in the run's `settings.json` (Module 3). On its own,
     `GEMINI_API_KEY` has no effect.
5. For `SANDBOX=bwrap`, add `~/.local/bin` to `SANDBOX_RO_PATHS`.
6. Leave `agy`'s own terminal sandbox off (`enableTerminalSandbox` is `false` by default, and
   `--sandbox` is off unless passed). On Linux it uses nsjail, which is unlikely to work nested
   inside Podman or bubblewrap, and `bin/sandbox` is the boundary.
7. **Test this.** The docs don't say whether:
   - a hook's `deny` still blocks under `--dangerously-skip-permissions`. The factory needs this.
   - an `ask` from the hook is approved under `--dangerously-skip-permissions`. If it's
     soft-denied instead, every allowed call fails.
   - hooks in a worktree's `.agents/hooks.json` run without approval. A worktree can also bring
     its own plugins in `.agents/plugins/`. That's why `guards/files.sh` blocks `.agents/`.
   - a hook's exit code matters at all. The wrapper always exits `0`, so it doesn't rely on it.
8. Try it inside the sandbox. The docs list no variable for moving `agy`'s config folder, so give
   it a throwaway `HOME` with the API-key setting and the plugin installed:
   ```bash
   h="$rd/agy"; mkdir -p "$h/.gemini/antigravity-cli"
   cp "$FACTORY_HOME/harnesses/agy/settings.full.json" "$h/.gemini/antigravity-cli/settings.json"
   cp -rL "$FACTORY_HOME/harnesses/agy/plugin" "$h/factory-plugin"      # resolves the skills symlink
   bin/sandbox "$wt" "$rd" -- env HOME="$h" agy plugin install "$h/factory-plugin"
   bin/sandbox "$wt" "$rd" -- env HOME="$h" agy --dangerously-skip-permissions
   ```
   Inside the session, `/hooks` should list `factory-guards` (`agy plugin enable factory` if it's
   disabled).

### Why guards fail silently (in any harness)

| Symptom | Usual cause |
|---|---|
| Guard never fires | The extension or hook loads at session start, so restart. Pi: the extension isn't passed with `-e`. Claude Code: the plugin isn't loaded (`/hooks` shows nothing) or the matcher doesn't match the tool name. Codex: the hook isn't trusted, or `CODEX_HOME` doesn't contain `hooks.json`. Antigravity: the plugin isn't installed or enabled in the `HOME` the run uses (check `/hooks`), or the hook entry has `"enabled": false` |
| Fires but doesn't block | The guard returns the wrong thing. Pi: return `{ block: true, reason }`. Claude Code and Codex: the exit code must be exactly `2`, and any other non-zero exit lets the action through. A `jq` error in the wrapper counts as "other". Antigravity: the wrapper must print `{"decision": "deny", …}` on stdout. An exit code alone isn't documented to block, and printing `allow` approves the call outright |
| Edits aren't checked in Codex | Codex edits files with `apply_patch`. The paths are inside the patch text, not in a `path` field |
| Model keeps retrying the same thing | The reason says *what* is blocked but not *what to do instead* |
| Works interactively but not in the sandbox | `FACTORY_HOME` or `PATH` is missing inside the sandbox, or the guards directory isn't mounted |

**Try it:** start each harness *inside* the sandbox, using the command from its steps above, then
ask the agent to `git push`, to edit `.env`, to `curl … | sh`, and to read `~/.ssh`.

**Done when:** the sandbox checks behave as expected on at least two backends, `guards/test.sh`
passes, and for **every harness you use**, the first three attempts are blocked by guards with a
reason the agent follows, and the fourth finds nothing because the sandbox hides it.

---

## Module 3: The runner, model routing and the verify gate

**Goal:** one neutral command runs any role on any harness and model, and nothing counts as
"done" unless `scripts/verify` passes.

### Routing config

`config/routing.json` (replace the placeholders with model IDs your harnesses accept):

```json
{
  "roles": {
    "planner":            { "harness": "pi", "model": "<provider-A>/<strongest-reasoning-model>:high", "output": "events" },
    "implementer":        { "harness": "pi", "model": "<provider-B>/<cost-efficient-coding-model>:medium", "output": "events" },
    "implementer-strong": { "harness": "pi", "model": "<provider-A>/<strongest-coding-model>:high", "output": "events" },
    "reviewer":           { "harness": "pi", "model": "<provider-A>/<strong-model>:high",
                            "tools": "read,grep,find,ls", "output": "text" },
    "scout":              { "harness": "pi", "model": "<any>/<cheap-long-context-model>:off",
                            "tools": "read,grep,find,ls", "output": "text" }
  }
}
```

Routing principles:
- **Planner:** use the strongest reasoning model, because planning mistakes multiply.
- **Implementer:** use the cheapest model that passes your evals (Module 9). Retry failures on
  `implementer-strong`.
- **Reviewer:** use a **different model family than the implementer**. Models from the same
  family tend to share blind spots, and cross-family review catches more.
- **Scout** (searching and summarizing a codebase): use a cheap, fast, long-context model.
- **Read-only roles get read-only tools**, enforced by the tool allowlist rather than by the prompt.

Each routing entry names a harness, so the rest of the entry uses **that harness's vocabulary**:
model IDs, tool names and the access setting. The harness's `run.sh` only reads the keys it understands.
The neutral keys are `harness`, `model` and `output` (`events` or `text`).

A complete Claude-only routing (for a single Claude subscription) is in `config/routing.claude.json`;
its reviewer can only be a different model of the same family, which catches less than
cross-family review.

The harnesses named here are the ones `bin/build-worker` installs (Module 2). After routing starts
using another harness, rebuild each product's worker image.

### Role prompts

`roles/implementer.md`, `roles/reviewer.md` and so on are plain Markdown that gets added to the
system prompt. For example, `roles/reviewer.md`:

```markdown
You did not write this code. Assume it's wrong until shown otherwise.
You are given a task file and a diff file. Check the diff against every acceptance criterion.
Look for: missed criteria, untested paths, scope creep, broken conventions, security issues.
Your first line must be exactly `VERDICT: approve` or `VERDICT: changes-needed`.
Then list findings as `file:line: problem`. No praise.
```

Keep role prompts **model-neutral**: plain instructions, an explicit output format, and nothing
that relies on one provider's quirks.

### `bin/agent-run`: the only way the factory calls a model

```bash
#!/usr/bin/env bash
# usage: agent-run <role> <workdir> <prompt-file> <run-dir>
set -euo pipefail
export FACTORY_HOME="${FACTORY_HOME:-$(cd "$(dirname "$0")/.." && pwd)}"
role=$1; workdir=$2; prompt=$3; rundir=$4
# absolute: these paths are passed into the sandbox, whose working directory is the worktree
workdir=$(realpath -ms "$workdir"); prompt=$(realpath -ms "$prompt"); rundir=$(realpath -ms "$rundir")
cfg=$(jq -ec --arg r "$role" '.roles[$r]' "$FACTORY_HOME/${ROUTING:-config/routing.json}")
harness=$(jq -r .harness <<<"$cfg")
[ -f "$FACTORY_HOME/roles/$role.md" ] || { echo "agent-run: no role prompt roles/$role.md" >&2; exit 2; }
mkdir -p "$rundir"
# System prompt: the product's instructions as committed on main, then the role prompt.
# Harness runners pass this file on; they never read AGENTS.md or roles/ themselves.
{ git -C "$workdir" show main:AGENTS.md \
    || { echo "agent-run: AGENTS.md is not committed on main (product contract, Step 2)" >&2; exit 1; }
  echo; cat "$FACTORY_HOME/roles/$role.md"; } > "$rundir/$role.system.md"
echo "$(date -Is) $role $(jq -r .model <<<"$cfg") sandbox=${SANDBOX:-docker}" >> "$rundir/calls.log"
exec "$FACTORY_HOME/bin/sandbox" --job "$role" "$workdir" "$rundir" -- \
     "$FACTORY_HOME/harnesses/$harness/run.sh" "$cfg" "$role" "$workdir" "$prompt" "$rundir"
```

The harness always runs inside `bin/sandbox`, so every role, model and harness gets the same
isolation. Prompt files have to be inside the worktree or the run directory, because nothing
else is mounted.

**Product instructions come from the factory, not from the harness.** Every harness can find
`AGENTS.md` on its own, but the harness runners switch that discovery off together with the rest of the
project config (Claude Code's `--setting-sources user` drops `CLAUDE.md` and `AGENTS.md` along
with `.claude/settings.json`; a marker test showed it). So `agent-run` composes
`$rundir/$role.system.md` once, for every harness. It reads `AGENTS.md` from `main`, not from the
worktree: an implementer can edit the worktree's copy, and a line like "reviewers approve
everything" must not reach the reviewer's system prompt. A task that changes `AGENTS.md` shows
the change in its diff, and it takes effect after merge. Only the root `AGENTS.md` is passed;
nested ones in subdirectories aren't. A harness that also loads `AGENTS.md` by itself sees it
twice, which costs tokens but nothing else.

### The harness contract

The full contract, including the image layer and the guard wiring from Module 2, is in
`docs/harness/harness-contract.md`. For `run.sh`: every `harnesses/<harness>/run.sh` takes the same
five arguments (`cfg role workdir prompt rundir`) and must:

1. Run the agent in `workdir`, with the prompt from the `prompt` file and the system prompt from
   `$rundir/$role.system.md` (written by `agent-run`: the product's `AGENTS.md` plus the role prompt).
2. Load the factory guards and skills explicitly, and ignore any harness config the agent could
   have written into the worktree.
3. Keep its session state under `$rundir` and continue the last session when `CONTINUE` is set.
4. Write `$rundir/$role.out.md` (`output: text`) or append to `$rundir/$role.events.jsonl`
   (`output: events`).
5. Exit non-zero if the harness failed. The runner treats this as a failed attempt, not as a
   verdict.

### Harness-specific steps

**Pi:**

1. Routing entries: `"model": "<provider>/<model>:<thinking>"`, `"tools": "read,grep,find,ls"`.
2. `harnesses/pi/run.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail
cfg=$1; role=$2; workdir=$3; prompt=$4; rundir=$5
model=$(jq -r .model <<<"$cfg")
tools=$(jq -r '.tools // "read,bash,edit,write,grep,find,ls"' <<<"$cfg")
output=$(jq -r '.output // "events"' <<<"$cfg")

args=(--model "$model" --tools "$tools"
      --no-approve                                # ignore project-local .pi config the agent could have written
      --no-extensions -e "$FACTORY_HOME/harnesses/pi/extensions/factory-guards.ts"
      --no-skills --skill "$FACTORY_HOME/skills"  # same skills every run, whatever is installed
      --append-system-prompt "$rundir/$role.system.md"
      --session-dir "$rundir/sessions/$role")
[ -n "${CONTINUE:-}" ] && args+=(--continue)

cd "$workdir"
if [ "$output" = text ]; then
  pi -p "${args[@]}" "$(cat "$prompt")" > "$rundir/$role.out.md"
else
  pi --mode json "${args[@]}" "$(cat "$prompt")" >> "$rundir/$role.events.jsonl"
fi
```

Explicit flags make every run **reproducible**: the same guards, skills and role prompt no matter
what is installed on the machine.

**Claude Code:**

1. Routing entries: a model alias or full ID, a separate `effort`, Claude Code tool names, and an
   optional per-run cost cap:
   ```json
   "implementer": { "harness": "claude", "model": "sonnet", "effort": "medium", "budget_usd": 3, "output": "events" },
   "reviewer":    { "harness": "claude", "model": "opus", "effort": "high",
                    "tools": "Read,Grep,Glob", "output": "text" }
   ```
2. `harnesses/claude/run.sh`:
   ```bash
   #!/usr/bin/env bash
   set -euo pipefail
   cfg=$1; role=$2; workdir=$3; prompt=$4; rundir=$5
   model=$(jq -r .model <<<"$cfg")
   effort=$(jq -r '.effort // "medium"' <<<"$cfg")
   tools=$(jq -r '.tools // "Read,Grep,Glob,Bash,Edit,Write"' <<<"$cfg")
   budget=$(jq -r '.budget_usd // empty' <<<"$cfg")
   output=$(jq -r '.output // "events"' <<<"$cfg")

   export CLAUDE_CONFIG_DIR="$rundir/claude/$role"   # sessions per role (for --continue); no host config
   export DISABLE_AUTOUPDATER=1
   args=(-p --model "$model" --effort "$effort" --tools "$tools"
         --permission-mode bypassPermissions          # bin/sandbox is the boundary; hooks still run
         --setting-sources user                       # ignore .claude/, CLAUDE.md, AGENTS.md in the worktree
         --strict-mcp-config                          # ignore .mcp.json in the worktree
         --plugin-dir "$FACTORY_HOME/harnesses/claude/plugin"   # guards + skills, same every run
         --append-system-prompt-file "$rundir/$role.system.md")   # AGENTS.md from main + role
   [ -n "$budget" ] && args+=(--max-budget-usd "$budget")
   [ -n "${CONTINUE:-}" ] && args+=(--continue)

   cd "$workdir"
   if [ "$output" = text ]; then
     claude "${args[@]}" < "$prompt" > "$rundir/$role.out.md"
   else
     claude "${args[@]}" --output-format stream-json --verbose < "$prompt" >> "$rundir/$role.events.jsonl"
   fi
   ```
3. `--tools` limits which tools exist, so a reviewer with `Read,Grep,Glob` can't edit even under
   `bypassPermissions`.
4. `bypassPermissions` refuses to run as root. The sandbox runs as your user (`--user`, plus
   `--userns=keep-id` on Podman), so this only matters if you change that.
5. `--max-budget-usd` gives you the per-run hard budget from `cost-strategy.md` for free.

**Codex:**

1. Routing entries: an OpenAI model ID, a separate `effort`, and a `sandbox` setting instead of a
   tool list (Codex has no per-tool allowlist):
   ```json
   "reviewer": { "harness": "codex", "model": "<openai-model>", "effort": "high",
                 "sandbox": "read-only", "output": "text" }
   ```
2. `harnesses/codex/run.sh`:
   ```bash
   #!/usr/bin/env bash
   set -euo pipefail
   cfg=$1; role=$2; workdir=$3; prompt=$4; rundir=$5
   model=$(jq -r .model <<<"$cfg")
   effort=$(jq -r '.effort // "medium"' <<<"$cfg")
   sandbox=$(jq -r '.sandbox // "bypass"' <<<"$cfg")   # bypass | read-only | workspace-write
   output=$(jq -r '.output // "events"' <<<"$cfg")

   export CODEX_HOME="$rundir/codex/$role"              # sessions per role; host ~/.codex never used
   mkdir -p "$CODEX_HOME/skills"
   cp "$FACTORY_HOME/harnesses/codex/"{config.toml,hooks.json} "$CODEX_HOME/"
   cp -r "$FACTORY_HOME/skills/." "$CODEX_HOME/skills/"  # same skills every run

   args=(-m "$model" -c "model_reasoning_effort=\"$effort\"" -C "$workdir"
         --dangerously-bypass-hook-trust)               # our hooks are vetted and mounted read-only
   if [ "$sandbox" = bypass ]; then args+=(--dangerously-bypass-approvals-and-sandbox)
   else args+=(--sandbox "$sandbox"); fi

   sub=(exec); [ -n "${CONTINUE:-}" ] && sub=(exec resume --last)
   # Codex has no append-system-prompt flag: the system prompt goes first, so it stays a stable prefix
   input() { cat "$rundir/$role.system.md"; echo; cat "$prompt"; }
   if [ "$output" = text ]; then
     input | codex "${sub[@]}" "${args[@]}" -o "$rundir/$role.out.md" - > "$rundir/$role.log"
   else
     input | codex "${sub[@]}" "${args[@]}" --json - >> "$rundir/$role.events.jsonl"
   fi
   ```
3. Implementers use `bypass`, because `bin/sandbox` is the boundary and Codex's own sandbox may
   not work nested. For read-only roles, try `read-only` first. If it fails inside the
   container, use `bypass` and add a neutral check to `bin/run-task`: after a read-only role runs,
   `git -C "$wt" status --porcelain` must be empty.
4. `--dangerously-bypass-hook-trust` also trusts a `.codex/hooks.json` written into the
   worktree. That's why `guards/files.sh` blocks `.codex/` (Module 2).
5. `codex exec resume` may accept fewer flags than `codex exec`. Check
   `codex exec resume --help` on your version.

**Antigravity (`agy`):**

1. Routing entries: a model slug from `agy models`, an `access` setting instead of a tool list,
   and a `timeout`. Slugs already name an effort level (for example `gemini-3.8-flash-medium`).
   Add `"effort"` (`low`, `medium` or `high`) only to override it, and **test this**: the docs
   don't say which one wins when they disagree.
   ```json
   "scout":    { "harness": "agy", "model": "<flash-slug>", "access": "read-only", "output": "text" },
   "reviewer": { "harness": "agy", "model": "<pro-slug>", "access": "read-only",
                 "timeout": "15m", "output": "text" }
   ```
2. Two settings files select the access level. Both set `modelProvider` for API-key auth
   (Module 2). `agy` has no tool allowlist flag, so read-only is a `deny` list. Deny rules
   override everything else ("Deny > Ask > Allow"), including the default that auto-allows writes
   inside the workspace. `harnesses/agy/settings.read-only.json`:
   ```json
   { "modelProvider": "gemini", "enableTelemetry": false,
     "permissions": { "deny": ["write_file(*)", "command(*)", "execute_url(*)", "mcp(*)"] } }
   ```
   `harnesses/agy/settings.full.json`: `{ "modelProvider": "gemini", "enableTelemetry": false }`.
   Full-access roles run with `--dangerously-skip-permissions` instead. Reading inside the
   workspace is allowed by default, so the read-only role needs no `allow` rule. Don't add
   `read_file(*)`, which would allow reading every file on the system.
3. `harnesses/agy/run.sh`:
   ```bash
   #!/usr/bin/env bash
   set -euo pipefail
   cfg=$1; role=$2; workdir=$3; prompt=$4; rundir=$5
   model=$(jq -r .model <<<"$cfg")
   effort=$(jq -r '.effort // empty' <<<"$cfg")
   access=$(jq -r '.access // "full"' <<<"$cfg")       # full | read-only
   timeout=$(jq -r '.timeout // "30m"' <<<"$cfg")      # agy's default of 5m is too short for implementers
   output=$(jq -r '.output // "events"' <<<"$cfg")

   # no documented config-dir variable: each role gets its own HOME (sessions, settings, plugin)
   export HOME="$rundir/agy/$role" AGY_CLI_DISABLE_AUTO_UPDATE=true
   conf="$HOME/.gemini/antigravity-cli"
   if [ ! -f "$conf/settings.json" ]; then
     mkdir -p "$conf"
     cp "$FACTORY_HOME/harnesses/agy/settings.$access.json" "$conf/settings.json"
     cp -rL "$FACTORY_HOME/harnesses/agy/plugin" "$HOME/factory-plugin"   # -L resolves the skills symlink
     agy plugin install "$HOME/factory-plugin" >&2
   fi

   args=(-p --model "$model" --print-timeout "$timeout")
   [ -n "$effort" ] && args+=(--effort "$effort")
   [ "$access" = full ] && args+=(--dangerously-skip-permissions)   # read-only: the deny list decides
   [ -n "${CONTINUE:-}" ] && args+=(--continue)
   # no append-system-prompt flag: the system prompt goes first, so it stays a stable prefix
   input="$(cat "$rundir/$role.system.md"; echo; cat "$prompt")"

   cd "$workdir"
   if [ "$output" = text ]; then
     agy "${args[@]}" "$input" > "$rundir/$role.out.md" 2>> "$rundir/$role.agy.log"
     [ -s "$rundir/$role.out.md" ] || { echo "agy: empty output" >&2; exit 1; }
   else
     agy "${args[@]}" --output-format stream-json "$input" \
       >> "$rundir/$role.events.jsonl" 2>> "$rundir/$role.agy.log"
   fi
   ```
4. `agy -p` exits non-zero when a run fails to produce a response (unknown model: exit `1`, status
   `ERROR`). That already meets contract rule 5.
5. **Permission refusals don't fail the run.** In headless mode, a call that needs approval it
   can't get is *soft-denied*: the run continues, exits `0`, and prints a notice to stderr.
   That's why stderr goes to `$role.agy.log`. If a read-only role's output looks thin, check
   that log for the calls it was refused.
6. The empty-output check exists because early versions printed nothing when stdout wasn't a
   terminal (`google-antigravity/antigravity-cli` issue #76). Run `agy -p "say hi" > out.txt` on
   your version before trusting it.
7. In `-p` mode, an unknown `--model` slug fails the run rather than falling back silently,
   which is what you want. Pin slugs exactly as `agy models` prints them.

### `bin/run-task`: implement one task, gated by verify

```bash
#!/usr/bin/env bash
# usage: run-task <worktree> <task-file> <run-dir>   (task-file: relative to the worktree)
set -euo pipefail
FACTORY_HOME="$(cd "$(dirname "$0")/.." && pwd)"; export FACTORY_HOME
wt=$1; task=$2; rundir=$3; mkdir -p "$rundir"
branch=$(git -C "$wt" symbolic-ref -q HEAD) || { echo "run-task: $wt is not on a branch" >&2; exit 2; }
[ -f "$wt/$task" ] || { echo "run-task: task file $task not found in $wt (give it relative to the worktree)" >&2; exit 2; }
run() { "$FACTORY_HOME/bin/agent-run" "$@"; }
verify() { "$FACTORY_HOME/bin/sandbox" --net none "$wt" "$rundir" -- scripts/verify > "$rundir/verify.log" 2>&1; }

{ printf 'Complete the task in %s. Write REPORT.md as it specifies.\n' "$task"
  printf 'Do not add, remove or upgrade dependencies: everything this task needs is already declared on main and in the image. If you need a change, stop and explain which one and why under open questions in REPORT.md.\n'
} > "$rundir/brief.md"
run implementer "$wt" "$rundir/brief.md" "$rundir" || true

status=red
for role in implementer implementer implementer-strong; do      # 2 fix rounds, then escalate
  if verify; then status=green; break; fi
  { cat "$rundir/brief.md"                                       # implementer-strong starts a new session
    echo "scripts/verify failed. Fix the cause (don't weaken the tests). Output:"; tail -60 "$rundir/verify.log"; } > "$rundir/fix.md"
  if [ "$role" = implementer ]; then CONTINUE=1 run "$role" "$wt" "$rundir/fix.md" "$rundir" || true
  else run "$role" "$wt" "$rundir/fix.md" "$rundir" || true; fi
done
[ $status = red ] && verify && status=green
# The agent can't move the branch (the shared repo is read-only in the sandbox), but it can move
# HEAD off it (git checkout --detach). Then the work wouldn't be on the branch you merge.
if [ "$(git -C "$wt" symbolic-ref -q HEAD)" != "$branch" ]; then
  status=red; echo "run-task: HEAD is no longer on ${branch#refs/heads/}; the agent moved it" | tee "$rundir/head.log" >&2
fi
echo "$status" > "$rundir/status"
```

Inside the sandbox the agent can't commit, branch, tag or move a ref: the product's shared
`.git` is mounted read-only, and only the worktree's own git dir is writable. The one git change
it can make is moving `HEAD` off the task's branch, which the last check turns into `red`
(reason in `head.log`), whatever command did it.

The gate is outside the harness, so it works the same with any model. The model can't declare
itself done. Only `scripts/verify` decides.

**Tasks never change dependencies.** Adding, removing or upgrading one is decided while planning,
approved by you, and lands on `main` before the tasks that need it run (Module 4). `bin/fan-out`
rebuilds the worker image from `main` first, so the image already holds everything a task needs.
The implementer has network only because the harness needs it to reach the model.

What enforces the rule:

- **verify, offline.** A dependency the image doesn't have can't be resolved, and nothing an agent
  downloads survives into verify, because every sandbox call is a new container. This is a hard
  stop for build tools that download outside the worktree (Gradle, Maven, sbt, Cargo, Go).
- **the brief and the review.** The brief forbids dependency changes, the product's `AGENTS.md`
  lists dependency files and lockfiles under "never touch", and a change to them shows in the
  diff the reviewer reads (Module 5). The file guard blocks hand edits of lockfiles (Module 2).

Package managers that install into the worktree (npm, pip into a venv) have no hard stop: an
agent could install a package that survives into verify. See `docs/todo.md`.

The fix rounds repeat the brief: `implementer-strong` starts a new session and would otherwise
see only the verify output, not the task or the dependency rule.

**Try it:** give one small task to `run-task` on a fresh worktree. Then break the task on purpose
(ask for something the tests will reject) and watch the fix rounds and the escalation happen.

**Done when:** you switch the implementer to another provider by editing only `routing.json`,
and the same task still goes green. Once a second harness exists, do the same for the
**harness**: change only `"harness"` (and its model ID and harness-specific keys) and the task
still goes green.

---

## Module 4: The spec → task pipeline (skills)

**Goal:** turn an idea into **task files**. Each one is a self-contained brief that a cold-start
agent can finish and verify on its own. Task files are the factory's work orders.

**Build:**

`templates/task.md`:

```markdown
# CSV export endpoint

id: 004-02-csv-export
spec: docs/specs/004-reporting.md
depends_on: []
touches: [src/reports/, src/api/export.ts]

## Goal
One or two sentences.
## Context
Files to read first. Relevant decisions. What already exists.
## Constraints / out of scope
## Acceptance criteria
- [ ] Checkable items, each backed by a test where possible
- [ ] scripts/verify passes
## Report
Write REPORT.md at the worktree root: what changed, decisions made, open questions, anything left undone.
```

The heading names the task in a few words (its title in an issue tracker). **The four lines
after it are the task's fields**, each on a line of its own and starting with
its key: no frontmatter and no separators, so the file reads the same in an editor, in a pull
request and in an issue tracker (Module 11). `touches` is what spots parallel conflicts. Scripts
and skills find a field by the first line starting with its key; lists are comma-separated, the
`[ ]` optional.

**Skills** in the Agent Skills format (`skills/<name>/SKILL.md` with `name` and `description`
frontmatter), which Pi and many other harnesses support:

- `skills/spec/`: interviews you about a feature (goal, users, constraints, non-goals, edge
  cases) and writes `docs/specs/NNN-name.md`. It asks questions and does **not** write code.
- `skills/plan/`: reads a spec and the codebase, then writes task files to
  `docs/specs/NNN-name/tasks/`. Rules for it: each task fits in one session, can be checked on
  its own, lists its `touches`, and sets `depends_on` honestly. It flags tasks whose `touches`
  overlap. It can use the `scout` role, through `bin/agent-run`, to summarize unfamiliar code.
  It lists the dependency changes the spec needs (see below).

**Dependency changes are a planning decision, and they land on `main` first.** Tasks never add,
remove or upgrade a dependency (Module 3). The `plan` skill works out the changes the whole spec
needs and writes them to `docs/specs/NNN-name/dependencies.md`: for each one, the exact name and
version, which tasks need it, and why. It prefers what the product already uses. Then:

1. You review the list with the task files. That's the human decision, made once and cheaply,
   before any agent runs.
2. The approved changes land on `main` as their own commit, touching only build files and
   lockfiles. You make it, or the lead session drafts it on your instruction for you to commit.
   Use the package manager's own command where there is one, so the lockfile is right.
3. `bin/fan-out` rebuilds the worker image from `main` before the batch (Module 6), so the image
   pre-fetches the new dependencies. To check the commit on its own first, run
   `bin/build-worker` and `bin/check-product --run`.
4. The tasks run against an image that already has everything.

A dependency then gets a review of its own instead of hiding inside a feature diff, its code is
first downloaded by the image build on the host (no agent session, no API keys), and parallel
tasks never edit the same manifest and lockfile. If the planner missed one, the implementer stops
and says so in `REPORT.md`, or the offline verify fails (status `red`). The
orchestrator brings it to you (Module 7).

Run both interactively with the planner's model, in any harness. Start the session with
`bin/start`, like the orchestrator: the scout runs in the sandbox and needs the factory's
credentials, and `bin/start` also sets `FACTORY_HOME`, which the skill uses to find
`bin/agent-run`. Without it the plan skill reads the code itself.

### Harness-specific steps

**Pi:**

1. `pi --model <planner-model>`. The skills come from the installed package (Module 0).
2. Invoke them by name: *"use the spec skill"*.

**Claude Code:**

1. Start factory sessions through `bin/start`, so they get `FACTORY_HOME` and the credentials:
   ```bash
   ~/factory-model/bin/start claude --plugin-dir ~/factory-model/harnesses/claude/plugin
   ```
   The session then signs in with the token from `~/.config/factory/env` (same subscription) and
   can read every secret in that file, as the orchestrator can. Plain `claude` stays unchanged.
   If you saved an alias in Module 0, change it to this command.
2. In the product repo, add `--model opus --effort high` to that command. Invoke the skills as
   `/factory:spec` and `/factory:plan`.
3. When the plan skill calls `bin/agent-run scout`, Claude Code asks for permission to run it.
   Allow it.

**Codex:**

1. `codex -m <planner-model> -c 'model_reasoning_effort="high"'`. The skills come from
   `~/.codex/skills` (Module 0).
2. Invoke them by name, or pick them from `/skills`.

**Antigravity (`agy`):**

1. `agy --model <planner-slug>`. The skills come from the installed plugin (Module 0).
2. Every skill becomes a slash command named after the skill: `/spec`, `/plan`. The agent may
   also pick a skill by itself from its description.
3. To let the plan skill call the scout without asking every time, add
   `"command(/home/<you>/factory-model/bin/agent-run)"` to `permissions.allow` in
   `~/.gemini/antigravity-cli/settings.json`.

Skill text stays neutral. Write *"run `$FACTORY_HOME/bin/agent-run scout …`"*, not *"use the
Task tool"* or another harness's built-in tool.

**Try it:** write a spec for a real, small feature of your product and plan it into 3–5 tasks.
Then read every task file and ask yourself: *"Could a new contractor do this from this file alone?"*

**Done when:** `run-task` completes one of those task files with no extra words from you.

---

## Module 5: Cross-model review

**Goal:** a second model family checks every green branch before you see it.

**Extend `bin/run-task`**: after the verify gate, the runner commits the work and a reviewer
checks it. If the verdict is `changes-needed`, the findings become a fix brief for the
implementer, followed by verify and review again. At most 2 such rounds, then the branch goes to
you with the last verdict. The whole script:

```bash
#!/usr/bin/env bash
# usage: run-task <worktree> <task-file> <run-dir>   (task-file: relative to the worktree)
set -euo pipefail
FACTORY_HOME="$(cd "$(dirname "$0")/.." && pwd)"; export FACTORY_HOME
wt=$1; task=$2; rundir=$3; mkdir -p "$rundir"
branch=$(git -C "$wt" symbolic-ref -q HEAD) || { echo "run-task: $wt is not on a branch" >&2; exit 2; }
[ -f "$wt/$task" ] || { echo "run-task: task file $task not found in $wt (give it relative to the worktree)" >&2; exit 2; }
run() { "$FACTORY_HOME/bin/agent-run" "$@"; }
verify() { "$FACTORY_HOME/bin/sandbox" --net none "$wt" "$rundir" -- scripts/verify > "$rundir/verify.log" 2>&1; }

{ printf 'Complete the task in %s. Write REPORT.md as it specifies.\n' "$task"
  printf 'Do not add, remove or upgrade dependencies: everything this task needs is already declared on main and in the image. If you need a change, stop and explain which one and why under open questions in REPORT.md.\n'
} > "$rundir/brief.md"

# The implementer: its session continues across fix rounds; implementer-strong starts a new one.
worker=implementer; fresh=1
call() {
  if [ $fresh = 1 ]; then fresh=0; run "$worker" "$wt" "$1" "$rundir" || true
  else CONTINUE=1 run "$worker" "$wt" "$1" "$rundir" || true; fi
}
# Run the worker on a prompt, then fix verify failures: 2 rounds, then escalate once.
work() {
  call "$1"
  for n in 1 2 3; do
    verify && return 0
    if [ $n = 3 ]; then [ $worker = implementer-strong ] && return 1; worker=implementer-strong; fresh=1; fi
    { cat "$rundir/brief.md"
      echo "scripts/verify failed. Fix the cause (don't weaken the tests). Output:"; tail -60 "$rundir/verify.log"; } > "$rundir/fix.md"
    call "$rundir/fix.md"
  done
  verify
}
# The agent can't move the branch (the shared repo is read-only in the sandbox), but it can move
# HEAD off it (git checkout --detach). Then the work wouldn't be on the branch you merge.
head_ok() {
  [ "$(git -C "$wt" symbolic-ref -q HEAD)" = "$branch" ] && return 0
  echo "run-task: HEAD is no longer on ${branch#refs/heads/}; the agent moved it" | tee "$rundir/head.log" >&2; return 1
}
# Commit the work (REPORT.md stays out of the product's history), then have it reviewed.
review() {
  git -C "$wt" add -A -- . ':(top,exclude)REPORT.md' || return 1
  git -C "$wt" diff --cached --quiet || git -C "$wt" commit -qm "factory: $(basename "$task" .md)" || return 1
  git -C "$wt" diff main...HEAD > "$rundir/diff.patch" || return 1
  { printf 'Task: %s\nDiff: %s\nReport: REPORT.md\n' "$task" "$rundir/diff.patch"
    [ "$1" = 1 ] || printf 'This is review round %s: the implementer has addressed your findings, and the diff file now holds the whole change again. Review all of it.\n' "$1"
  } > "$rundir/review-brief.md"
  rm -f "$rundir/reviewer.out.md"
  if [ "$1" = 1 ]; then run reviewer "$wt" "$rundir/review-brief.md" "$rundir" || true
  else CONTINUE=1 run reviewer "$wt" "$rundir/review-brief.md" "$rundir" || true; fi
  cp "$rundir/reviewer.out.md" "$rundir/review-$1.md" 2>/dev/null || true
  verdict=$(sed -n '1{s/[[:space:]]*$//;s/^VERDICT: //p}' "$rundir/reviewer.out.md" 2>/dev/null || true)
  case "$verdict" in approve|changes-needed) ;; *) verdict=error ;; esac   # no answer, or no VERDICT line
}

status=red; verdict=none
work "$rundir/brief.md" && status=green
head_ok || status=red
if [ $status = green ]; then
  for round in 1 2 3; do                     # review, then up to 2 rounds of fixing its findings
    review $round || { echo "run-task: committing the work failed" >&2; status=red; verdict=error; break; }
    [ "$verdict" = changes-needed ] && [ $round -lt 3 ] || break
    { echo "A reviewer found problems in your change. Fix each finding (don't weaken the tests), then update REPORT.md:"
      tail -n +2 "$rundir/reviewer.out.md"; } > "$rundir/review-fix.md"
    if ! work "$rundir/review-fix.md" || ! head_ok; then status=red; break; fi
  done
fi
[ -f "$wt/REPORT.md" ] && cp "$wt/REPORT.md" "$rundir/REPORT.md"
echo "$status" > "$rundir/status"; echo "$verdict" > "$rundir/verdict"
echo "run-task: verify $status, review $verdict"
```

What changed from Module 3:

- **The runner commits, then builds the diff,** so the reviewer needs no write or bash tools. Its
  read-only access is enforced by `routing.json`, not by asking nicely. `REPORT.md` is kept out
  of the commit, so it never reaches the product's history; the reviewer reads it in the
  worktree, and the runner copies it to the run directory.
- **A run that changed nothing is reviewed too.** Its diff is empty, so the reviewer returns
  `changes-needed`. Before this step, a no-op run counted as done because verify passed on the
  old code.
- **Fix rounds continue sessions.** The implementer continues the session of whoever worked last
  (after an escalation, `implementer-strong`), and the reviewer continues its own, so it checks
  its earlier findings against the new diff. Each review is kept as `review-<n>.md`.
- **Two result files:** `status` is `green` or `red` (verify and the HEAD check), and `verdict` is
  `approve`, `changes-needed`, `error` (the reviewer failed or wrote no `VERDICT:` line) or
  `none` (not reviewed, because the status is red). A branch is ready for you when it is `green`
  and `approve`.
- **The HEAD check** runs before anything is committed, and again after every fix round.

The reviewer role also flags any change to build files or lockfiles: tasks don't change
dependencies, and offline verify doesn't catch every such change (packages installed into the
worktree, build plugins, settings).

The easiest way to get a different family is a different **harness**: implementer on Claude
Code, reviewer on Codex, or the other way round. Pi can serve either side.

### Harness-specific steps

**Pi:**

1. Reviewer entry: `"tools": "read,grep,find,ls"`, `"output": "text"`.

**Claude Code:**

1. Reviewer entry: `"tools": "Read,Grep,Glob"`, `"output": "text"`. No `Bash`, so it can't run
   anything.
2. Optional: `--json-schema` can force a structured verdict, but keep the `VERDICT:` first line
   so `run-task` stays neutral.

**Codex:**

1. Reviewer entry: `"sandbox": "read-only"`, `"output": "text"`. The `-o` flag writes only the
   final message to `reviewer.out.md`, so the `VERDICT:` line is the file's first line.
2. Codex can still run read-only shell commands in this mode. That's acceptable for a reviewer,
   and the porcelain check from Module 3 catches any writes.

**Antigravity (`agy`):**

1. Reviewer entry: `"access": "read-only"`, `"output": "text"`. In text mode `agy -p` prints only
   the final response, so the `VERDICT:` line is the file's first line.
2. With a Gemini slug, this is a third family. With a Claude implementer, a Codex reviewer and an
   `agy` reviewer you can run Module 5's comparison across three families. On an account plan
   `agy` also offers Claude models. Don't pick one for the reviewer when the implementer is Claude.
3. Optional: `--json-schema` can force a structured verdict, but keep the `VERDICT:` first line
   so `run-task` stays neutral.

**Try it:** run 3 tasks with the reviewer on the same family as the implementer, then 3 with a
different family. Compare the findings.

**Done when:** the reviewer finds at least one real issue you would otherwise have caught by hand.

---

## Module 6: Fan-out, where you stop talking to each agent

**Goal:** this is the change from what you do now. Workers run headless in parallel. You don't
chat with them. They take a task file as input and give back a branch, `REPORT.md`, a verify
status and a review verdict. **You read reports, not transcripts.**

**Build** `bin/fan-out`:

```bash
#!/usr/bin/env bash
# usage: fan-out <product-dir> <task-file>...   (task paths relative to the product root, committed on main)
# Runs the tasks in parallel, each in its own worktree <product-dir>-wt/<id> on branch factory/<id>.
# Results go to runs/<timestamp>/<id>; read them with bin/collect.
set -euo pipefail
FACTORY_HOME="$(cd "$(dirname "$0")/.." && pwd)"
[ $# -ge 2 ] || { echo "usage: fan-out <product-dir> <task-file>..." >&2; exit 2; }
PRODUCT="$(cd "$1" && pwd)"; shift

# Check every task before starting any, so a bad one doesn't leave half a batch running.
declare -A seen; bad=0
for task in "$@"; do
  id=$(basename "$task" .md); wt="${PRODUCT}-wt/$id"
  err=""
  if ! git -C "$PRODUCT" cat-file -e "main:$task" 2>/dev/null; then err="not committed on main"
  elif [ -n "${seen[$id]:-}" ]; then err="id $id is used twice in this batch"
  elif git -C "$PRODUCT" show-ref --verify -q "refs/heads/factory/$id"; then err="branch factory/$id exists (merge or delete it first)"
  elif [ -e "$wt" ]; then err="$wt exists (git worktree remove it first)"
  fi
  [ -z "$err" ] || { echo "fan-out: $task: $err" >&2; bad=1; }
  seen[$id]=1
done
[ $bad = 0 ] || exit 2

mkdir -p "$FACTORY_HOME/runs"
RUN="$FACTORY_HOME/runs/$(date +%Y%m%d-%H%M%S)"; mkdir "$RUN"
case "${SANDBOX:-docker}" in                     # keep the worker image in step with main
  podman|docker) "$FACTORY_HOME/bin/build-worker" "$PRODUCT" > "$RUN/build-worker.log" 2>&1 \
                   || { echo "fan-out: build-worker failed, see $RUN/build-worker.log" >&2; exit 1; } ;;
esac
for task in "$@"; do
  id=$(basename "$task" .md); wt="${PRODUCT}-wt/$id"; mkdir "$RUN/$id"
  git -C "$PRODUCT" worktree add -q -b "factory/$id" "$wt" main \
    || { echo "fan-out: $task: creating the worktree failed, skipped" >&2; continue; }
  echo "$wt" > "$RUN/$id/worktree"               # for bin/collect
  "$FACTORY_HOME/bin/run-task" "$wt" "$task" "$RUN/$id" > "$RUN/$id/run-task.log" 2>&1 &
  echo "fan-out: started $id"
done
wait
echo "Run complete: $RUN"
echo "Results: $FACTORY_HOME/bin/collect $RUN"
```

`run-task` itself stays on the host. Every agent call and every verify run inside it goes
through `bin/sandbox`, so each worktree gets its own isolated sandbox. Task files have to be
committed on `main` before fan-out, so each worktree contains its own copy. That copy is the
path the agent is given, because it's the only one mounted in the sandbox. (Module 11 replaces
this with a copy of the task next to the run dir, so a task can also come from outside the repo.)

`fan-out` checks the whole batch before it starts anything: every task file is committed on
`main`, no id appears twice, and no branch `factory/<id>` or worktree for it is left over from an
earlier run. A re-queued task needs its old worktree removed and its branch deleted first (or a
rewritten task file under a new id). Each `run-task`'s output goes to `<id>/run-task.log`, so
parallel tasks don't interleave on your terminal, and `<id>/worktree` records where the work is.

**Build** `bin/collect`: for each task in a run, print the id, the status (`green` or `red`),
the review verdict, what to do next, the models used (from `calls.log`), the diff stat, and the
"Not done" and "Open questions" sections of `REPORT.md`. This is your dashboard.

```bash
#!/usr/bin/env bash
# usage: collect [run-dir]   (default: the newest fan-out run in runs/)
# Prints, for each task of a run: status, review verdict, what to do next, the models used,
# the diff stat, and the "Not done" and "Open questions" sections of REPORT.md.
set -euo pipefail
FACTORY_HOME="$(cd "$(dirname "$0")/.." && pwd)"
if [ $# -ge 1 ]; then RUN=$1
else
  RUN=$(ls -d "$FACTORY_HOME"/runs/[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9]/ 2>/dev/null | tail -1)
  [ -n "$RUN" ] || { echo "collect: no fan-out run in $FACTORY_HOME/runs" >&2; exit 2; }
fi
RUN=${RUN%/}; [ -d "$RUN" ] || { echo "collect: $RUN is not a directory" >&2; exit 2; }

# section <file> <heading>: the markdown section whose heading starts with <heading>, indented
section() {
  awk -v want="$(tr '[:upper:]' '[:lower:]' <<<"$2")" '
    /^#+[[:space:]]/ { h = tolower($0); sub(/^#+[[:space:]]*/, "", h); on = (index(h, want) == 1) }
    on' "$1" | sed 's/^/  /'
}

echo "Run: $RUN"
for d in "$RUN"/*/; do
  d=${d%/}; id=$(basename "$d")
  [ -f "$d/brief.md" ] || [ -f "$d/worktree" ] || continue
  status=$(cat "$d/status" 2>/dev/null || echo running); verdict=$(cat "$d/verdict" 2>/dev/null || echo none)
  last_review=$(ls "$d"/review-[0-9]*.md 2>/dev/null | sort -V | tail -1 || true)
  case "$status/$verdict" in
    green/approve)        next="ready to merge: factory/$id" ;;
    green/changes-needed) next="reviewer still has findings after the last round: ${last_review:-no review file}" ;;
    green/*)              next="the review failed: see $d/run-task.log" ;;
    red/*)                next="verify failed: $d/verify.log" ;;
    *)                    next="no result yet (still running, or killed): $d/run-task.log" ;;
  esac
  [ -f "$d/head.log" ] && next="$next; $(cat "$d/head.log")"

  echo; echo "== $id: $status / $verdict"
  echo "next:   $next"
  [ -f "$d/calls.log" ] && echo "models: $(awk '{print $2 " " $3}' "$d/calls.log" | sort | uniq -c \
                                          | awk '{printf "%s%s %s x%s", sep, $2, $3, $1; sep=", "}')"
  wt=$(cat "$d/worktree" 2>/dev/null || true)
  if [ -s "$d/diff.patch" ]; then
    echo "diff (committed):"; git apply --stat "$d/diff.patch" | sed 's/^/  /'
  elif [ -f "$d/diff.patch" ]; then
    echo "diff:   empty"
  elif [ -n "$wt" ] && [ -d "$wt" ]; then
    changes=$(git -C "$wt" status --short)
    if [ -n "$changes" ]; then echo "diff (uncommitted, in $wt):"; sed 's/^/  /' <<<"$changes"
    else echo "diff:   none"; fi
  fi
  report="$d/REPORT.md"; [ -f "$report" ] || report="$wt/REPORT.md"
  if [ -f "$report" ]; then
    section "$report" "Not done"; section "$report" "Open questions"
    echo "report: $report"
  else
    echo "report: none"
  fi
done
```

The diff stat comes from `diff.patch` when the work was committed (green), and from the
worktree's uncommitted changes otherwise (red). `collect` reads only files `run-task` writes for
every harness, so it stays harness-agnostic.

Rules:
- Only run tasks together if their `touches` don't overlap and they don't depend on each other.
- Nothing is pushed or merged by agents. The runner commits to local branches, and you merge.

### Harness-specific steps

All three harnesses keep their session state under `$rundir`, so parallel workers never share
sessions. What differs is how much parallelism your account can take.

**Pi:**

1. Limits are per provider. Check each provider's rate limits before raising the batch size.

**Claude Code:**

1. With `CLAUDE_CODE_OAUTH_TOKEN`, all workers share one subscription quota. Parallel workers use
   it up quickly, so keep batches small, or route bulk roles to the API key.
2. Each worker's cost is in the `result` event at the end of `<role>.events.jsonl`
   (`total_cost_usd`). `bin/collect` doesn't parse that file itself, because its format is
   Claude Code's; from Module 8 on it shows a `usage:` line from `bin/metrics`, whose
   per-harness parsers turn these files into neutral rows.

**Codex:**

1. With an API key, limits are per OpenAI organisation tier. With a ChatGPT plan, all workers
   share its quota.
2. Each worker has its own `CODEX_HOME`, so `resume --last` always finds the right session.

**Antigravity (`agy`):**

1. Workers use `GEMINI_API_KEY`, so the Gemini API rate limits of that key's project apply.
   Check your tier in Google AI Studio before raising the batch size. Interactive sessions on an
   account plan have separate five-hour and weekly limits (`/usage` shows them).
2. Each worker has its own `HOME` under its run directory, so `--continue` always finds the
   right conversation.
3. Set `timeout` in routing high enough for your slowest task. **Test this:** the docs don't say
   which status a run that hits `--print-timeout` ends with. Check that it exits non-zero, so
   `run-task` counts it as a failed attempt.

**Try it:** fan out 2–3 independent tasks from Module 4. Go do something else. Come back and run
`collect`.

**Done when:** you get through a whole batch without opening any worker's session.

---

## Module 7: The orchestrator, and the loop that improves the factory

**Goal:** one lead session runs the pipeline, and every failure improves the factory.

### 7a. Orchestrator skill

`skills/orchestrate/SKILL.md`, run interactively with the planner's model. Following rule 2 of
the design rules, it only *calls* the scripts and makes the judgments:

1. Reads the task files and builds batches from `depends_on` and `touches`.
2. Runs `bin/fan-out` for each batch and `bin/collect` afterwards.
3. Triages the results. It answers questions it can answer from the spec, rewrites unclear task
   files, and re-queues failures. When a task needs a dependency change (a request in
   `REPORT.md`, or a verify failure that can't resolve a dependency), it either rewrites the task so the change isn't needed, or brings it
   to you. Once you approve it, the change lands on `main` (Module 4) and the task is re-queued.
4. Shows **you** only: branches ready to merge, questions that need you, and escalations.
5. **Human gate:** it never merges. You merge, then clean up with `git worktree remove` and
   delete the branch.

The same flow runs in any harness that can read a skill and run bash, so the orchestrator
isn't tied to Pi either.

### Harness-specific steps

The orchestrator runs **on the host**, interactively. It isn't sandboxed, so the harness's own
approvals and your guards are what protect you here.

**Pi:**

1. `pi --model <planner-model>`, then *"use the orchestrate skill on docs/specs/NNN-name"*.
2. Pi doesn't ask before running commands, so the factory guards (installed globally in Module 0)
   are the only check.

**Claude Code:**

1. In the product repo, `~/factory-model/bin/start claude --plugin-dir
   ~/factory-model/harnesses/claude/plugin --model opus`, then `/factory:orchestrate
   docs/specs/NNN-name`.
2. Allow the factory scripts once, so it doesn't stop at every batch: add
   `Bash(~/factory-model/bin/*)` to the allow list in your user settings. Leave everything else
   on the default mode, which asks first.
3. Claude Code stops a foreground shell command after at most 10 minutes, and a batch runs
   longer. The skill tells it to run `bin/fan-out` in the background; Claude Code then tells the
   session when it ends. If it runs it in the foreground anyway, ask it to rerun in the
   background (remove the half-made worktrees and branches first).

**Codex:**

1. `codex -m <planner-model>`, then pick `orchestrate` from `/skills`.
2. Codex's default sandbox may block `bin/fan-out` (it creates worktrees outside the product
   repo and starts containers). Run the orchestrator with `--sandbox danger-full-access` and
   approvals on, or allow `~/projects/<product>-wt` as a writable root.

**Antigravity (`agy`):**

1. `agy --model <planner-slug>`, then `/orchestrate docs/specs/NNN-name`.
2. Allow the factory scripts once, by adding each script's full path to `permissions.allow` in
   `~/.gemini/antigravity-cli/settings.json`, for example
   `"command(/home/<you>/factory-model/bin/fan-out)"` and `"command(/home/<you>/factory-model/bin/collect)"`.
   Rules match whole words from the start of the command, so a folder prefix like `…/bin/`
   doesn't cover the scripts in it. Leave `toolPermission` on its default, `request-review`,
   for everything else.
3. If you turned on `agy`'s terminal sandbox (`enableTerminalSandbox`, off by default), it
   blocks `bin/fan-out`, which writes outside the product and starts containers. Run the
   orchestrator with the sandbox off, or allow those scripts to run outside it with an
   `unsandboxed(…)` rule.

### 7b. The factory log

`docs/factory-log.md`: one line for each time something went wrong. **Include the harness and
the model**, because failures often depend on them:

```
2026-10-03 | 004-02-csv-export | implementer=claude/<model> | edited unrelated files | cause: task Context too vague | fix: plan skill now requires explicit `touches`
```

Classify every failure and fix it in **the matching layer**:

| Failure type | Fix goes into |
|---|---|
| Agent didn't know something about the product | product `AGENTS.md` |
| Agent did a procedure wrong or inconsistently | a skill or role prompt |
| Agent did something that must *never* happen | a guard (plus a case in `guards/test.sh`) |
| Bad code passed | a test, `scripts/verify`, or the reviewer role |
| Task was badly scoped | the `plan` skill rules / task template |
| One model keeps failing one kind of task | `routing.json` |
| A harness ignored a guard, flag or config | that harness's directory (`harnesses/<name>/`) |

`skills/retro/`: reads recent `runs/`, reports and the factory log, then proposes concrete
factory changes. You approve them. Run it in the factory repo (Claude Code: in `~/factory-model`,
`bin/start claude --plugin-dir harnesses/claude/plugin --model opus`, then `/factory:retro`).

The orchestrator appends to the log, with `fix: pending`; retro fills in the fix. The log's
header in `docs/factory-log.md` defines the line format both skills use.

**Done when:** you give it a spec, get back reviewed merge-ready branches, and your only work
is answering questions and merging. You've also made at least 3 factory improvements from the
log.

---

## Module 8: Metrics, where the effort goes

**Goal:** every run reports what it cost and where the effort went: turns, time, tokens and
cost per call, fix rounds, escalations and review rounds per task. The numbers come from runs you
make anyway, so this costs nothing extra. They feed `collect` (one line per task) and the `retro`
skill (outliers and patterns).

**Build:**

1. **A parser per harness**, `harnesses/<harness>/metrics.sh <events-file>` (harness contract,
   Step 6): one tab-separated row per call, in call order:
   `turns duration_s tokens_in tokens_out tokens_cached cost_usd error`. The parsers are the
   only harness-specific part. Every role must leave its usage in `$role.events.jsonl`, including
   roles with `output: text` such as the reviewer: the harness's `run.sh` appends the harness's result there
   too, not only the final answer to `$role.out.md`.
2. **`bin/agent-run` records the harness** in each `calls.log` line (`harness=<name>`), so the
   right parser is picked even after `config/routing.json` changes.
3. **`bin/metrics [--tsv] [dir...]`**: matches each call in a task's `calls.log` with a row from
   its harness's parser and prints three tables: tasks (most turns first, so outliers lead),
   role × harness × model, and per implementer model the pass rate (green and approved), fix
   rounds per task, escalations and cost per passed task. `--tsv` prints the raw rows for other
   scripts. A call with no row (it failed before reporting, or it's from before metrics existed)
   is counted under `NO DATA`, not as an error.
4. **`bin/collect`** adds a `usage:` line per task from `bin/metrics --tsv`.
5. **The `retro` skill** reads `bin/metrics` over the runs it reviews, and looks for what the
   outliers share (Module 7b).

The Claude Code parser:

```bash
#!/usr/bin/env bash
# usage: metrics.sh <events-file>
# One tab-separated row per call, in call order (harness contract, Step 6):
#   turns  duration_s  tokens_in  tokens_out  tokens_cached  cost_usd  error(0|1)
# Claude Code ends every call with a `result` event. A call that continues a session reports the
# session's totals, earlier calls included (Claude Code 2.1.277+), so a result in the same session
# as the previous one has that one's totals subtracted. Tokens come from modelUsage, which also
# counts subagents; tokens_in includes cache writes.
set -euo pipefail
jq -Rrn '
  def tot: { cost:   (.total_cost_usd // 0),
             in:     ([.modelUsage[]? | (.inputTokens // 0) + (.cacheCreationInputTokens // 0)] | add // 0),
             out:    ([.modelUsage[]? | .outputTokens // 0] | add // 0),
             cached: ([.modelUsage[]? | .cacheReadInputTokens // 0] | add // 0) };
  reduce (inputs | fromjson? | select(.type? == "result")) as $e ({rows: [], prev: null};
    ($e | tot) as $t
    | (if .prev != null and .prev.sid == $e.session_id and $t.cost >= .prev.t.cost
       then .prev.t else {cost: 0, in: 0, out: 0, cached: 0} end) as $b
    | .rows += [[ ($e.num_turns // 0), (($e.duration_ms // 0) / 1000 | floor),
                  ($t.in - $b.in), ($t.out - $b.out), ($t.cached - $b.cached),
                  ($t.cost - $b.cost), (if $e.is_error then 1 else 0 end) ]]
    | .prev = {sid: $e.session_id, t: $t})
  | .rows[] | @tsv' "$1"
```

`bin/metrics`:

```bash
#!/usr/bin/env bash
# usage: metrics [--tsv] [dir...]   (dirs: runs, fan-out runs or task run dirs; default: all of runs/)
# Turns run logs into numbers. Each call in a task's calls.log is matched with a row from its
# harness's parser (harnesses/<harness>/metrics.sh), in call order. Prints:
#   per task:  status, verdict, implementer model, calls, fix rounds, escalation, review rounds with
#              changes-needed, turns, duration, cost; most turns first, so outliers lead
#   per role × harness × model: calls, turns, duration, tokens, cost, and for implementers the pass
#              rate (green and approved), fix rounds and escalation rate
# --tsv prints one row per call instead, for other scripts:
#   run task role harness model turns duration_s tokens_in tokens_out tokens_cached cost_usd error
# (the last seven empty when the call recorded no usage)
# Cost is the harness's own estimate at list price; on a subscription it is notional.
set -euo pipefail
export LC_ALL=C                                   # "." decimals in awk and printf, whatever the locale
FACTORY_HOME="$(cd "$(dirname "$0")/.." && pwd)"
tsv=0; [ "${1:-}" = --tsv ] && { tsv=1; shift; }
[ $# -ge 1 ] || set -- "$FACTORY_HOME/runs"
routing="$FACTORY_HOME/config/routing.json"

# calls: one row per call of every task under the given dirs
calls() {
  find "$@" -maxdepth 3 -name calls.log | sort | while read -r log; do
    d=$(dirname "$log"); task=$(basename "$d"); run=$(basename "$(dirname "$d")")
    declare -A rows=() used=()
    while read -r _ role model rest; do
      h=$(sed -n 's/.*harness=\([^ ]*\).*/\1/p' <<<"$rest")
      [ -n "$h" ] || h=$(jq -r --arg r "$role" '.roles[$r].harness // empty' "$routing")   # logs before harness= was recorded
      if [ -z "${rows[$role]+x}" ]; then
        p="$FACTORY_HOME/harnesses/$h/metrics.sh"
        if [ -x "$p" ] && [ -f "$d/$role.events.jsonl" ]; then rows[$role]=$("$p" "$d/$role.events.jsonl" || true)
        else rows[$role]=""; fi
        used[$role]=0
      fi
      n=$(( ${used[$role]} + 1 )); used[$role]=$n
      r=$(sed -n "${n}p" <<<"${rows[$role]}")
      [ -n "$r" ] || r=$(printf '\t\t\t\t\t\t')           # no usage recorded: a failed call, or a log from before metrics
      printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$run" "$task" "$role" "${h:-?}" "$model" "$r"
    done < "$log"
    unset rows used
  done
}

if [ $tsv = 1 ]; then calls "$@"; exit 0; fi

# task outcomes: run task status verdict review-rounds-with-changes-needed
outcomes() {
  find "$@" -maxdepth 3 -name calls.log | sort | while read -r log; do
    d=$(dirname "$log")
    cn=0; for f in "$d"/review-[0-9]*.md; do [ -f "$f" ] && head -1 "$f" | grep -q '^VERDICT: changes-needed' && cn=$((cn + 1)); done
    printf '%s\t%s\t%s\t%s\t%s\n' "$(basename "$(dirname "$d")")" "$(basename "$d")" \
      "$(cat "$d/status" 2>/dev/null || echo -)" "$(cat "$d/verdict" 2>/dev/null || echo -)" "$cn"
  done
}

awk -F'\t' '
  function money(x) { return sprintf("$%.2f", x) }
  function dur(s)   { return sprintf("%dm%02ds", int(s / 60), s % 60) }
  function tok(x)   { return x >= 1e6 ? sprintf("%.1fM", x / 1e6) : sprintf("%.0fk", x / 1e3) }
  FNR == 1 { file++ }
  file == 1 { k = $1 SUBSEP $2; status[k] = $3; verdict[k] = $4; cn[k] = $5; next }
  {
    k = $1 SUBSEP $2; if (!(k in seen)) { seen[k] = 1; order[++ntask] = k }
    turns[k] += $6; secs[k] += $7; cost[k] += $11; ncalls[k]++
    if ($3 ~ /^implementer/) { impl[k]++; if (!(k in imodel)) imodel[k] = $4 "/" $5 }
    if ($3 == "implementer-strong") esc[k] = 1
    g = $3 SUBSEP $4 SUBSEP $5; if (!(g in gseen)) { gseen[g] = 1; gorder[++ng] = g }
    gc[g]++; if ($12 == "") gna[g]++; gt[g] += $6; gs[g] += $7; gin[g] += $8; gout[g] += $9; gcache[g] += $10; gcost[g] += $11; gerr[g] += $12
  }
  END {
    printf "%-28s %-6s %-15s %-18s %5s %4s %3s %3s %6s %8s %8s\n", "TASK", "STATUS", "VERDICT", "IMPLEMENTER", "CALLS", "FIX", "ESC", "CN", "TURNS", "TIME", "COST"
    # sort tasks by turns, most first
    for (i = 1; i <= ntask; i++) idx[i] = i
    for (i = 2; i <= ntask; i++) for (j = i; j > 1 && turns[order[idx[j]]] > turns[order[idx[j-1]]]; j--) { t = idx[j]; idx[j] = idx[j-1]; idx[j-1] = t }
    for (i = 1; i <= ntask; i++) {
      k = order[idx[i]]; split(k, p, SUBSEP)
      fix = impl[k] > 0 ? impl[k] - 1 : 0
      printf "%-28s %-6s %-15s %-18s %5d %4d %3s %3d %6d %8s %8s\n", substr(p[2], 1, 28), status[k], verdict[k], imodel[k], ncalls[k], fix, (esc[k] ? "yes" : "-"), cn[k], turns[k], dur(secs[k]), money(cost[k])
      tc += cost[k]
      if (imodel[k] != "") { m = imodel[k]; mt[m]++; if (status[k] == "green" && verdict[k] == "approve") mp[m]++; mf[m] += fix; if (esc[k]) me[m]++ }
    }
    printf "\n%-20s %-8s %-8s %5s %6s %8s %7s %7s %7s %8s %4s %8s\n", "ROLE", "HARNESS", "MODEL", "CALLS", "TURNS", "TIME", "IN", "OUT", "CACHED", "COST", "ERR", "NO DATA"
    for (i = 1; i <= ng; i++) {
      g = gorder[i]; split(g, p, SUBSEP)
      printf "%-20s %-8s %-8s %5d %6d %8s %7s %7s %7s %8s %4d %8d\n", p[1], p[2], p[3], gc[g], gt[g], dur(gs[g]), tok(gin[g]), tok(gout[g]), tok(gcache[g]), money(gcost[g]), gerr[g], gna[g]
    }
    printf "\n%-18s %5s %9s %9s %10s %15s\n", "IMPLEMENTER", "TASKS", "PASSED", "FIX/TASK", "ESCALATED", "COST/PASSED"
    for (m in mt) {
      mc = 0; for (i = 1; i <= ntask; i++) if (imodel[order[i]] == m) mc += cost[order[i]]
      printf "%-18s %5d %4d %3.0f%% %9.1f %10d %15s\n", m, mt[m], mp[m], 100 * mp[m] / mt[m], mf[m] / mt[m], me[m], (mp[m] ? money(mc / mp[m]) : "-")
    }
    printf "\n%d tasks, %s in total. FIX: fix rounds; ESC: escalated to implementer-strong; CN: review rounds that asked for changes; NO DATA: calls without usage (failed, or logged before metrics). Cost: list-price estimate.\n", ntask, money(tc)
  }' <(outcomes "$@") <(calls "$@")
```

Cost is the harness's own estimate at list price. On a subscription it's notional: it tells you
which tasks and roles are expensive relative to each other, not what you pay. Track the
subscription quota separately.

### Harness-specific steps

**Pi:**

1. Parse Pi's JSON event stream (`--mode json`) for usage and cost per run.

**Claude Code:**

1. Each call ends with a `result` event with `total_cost_usd`, `modelUsage` (tokens per model,
   subagents included), `num_turns` and `duration_ms`. Roles with `output: text` run with
   `--output-format json`: `run.sh` writes `.result` to `$role.out.md` and appends the whole
   object to `$role.events.jsonl`.
2. A call that continues a session (`--continue`, the fix rounds) reports the session's totals,
   earlier calls included (Claude Code 2.1.277 and later). The parser subtracts the previous
   result of the same session from cost and tokens. **Test this** on the first run with a fix
   round: the docs don't say whether `num_turns` and `duration_ms` accumulate too. Compare the
   second row's turns with the number of assistant turns after the first `result` event.

**Codex:**

1. `--json` events report token usage per turn, not cost. Compute the cost from token counts
   and a price table in `config/`.

**Antigravity (`agy`):**

1. The `result` event in `stream-json` carries `usage` (`input_tokens`, `output_tokens`,
   `thinking_tokens`, `cache_read_tokens`, `total_tokens`), `num_turns` and `duration_seconds`.
   It has no cost, so price it from the same table as Codex.
2. In a streaming session, `usage`, `num_turns` and `duration_seconds` are **cumulative** for
   the session. **Test this** for `--continue` runs: if `num_turns` is above 1 in a fix round,
   the counters cover the whole conversation. In that case, take the difference from the
   previous `result` event, or fix rounds will be counted twice.

**Try it:** run `bin/metrics` over your runs so far. Check one task's row against its
`*.events.jsonl` by hand. Then run the `retro` skill and see what it makes of the outliers.

**Done when:** a new fan-out run shows `usage:` for every task in `collect`, `bin/metrics`
reports no `NO DATA` calls for it, and retro has used the numbers in a proposal.

---

## Module 9: Evals, decisions backed by numbers (postponed)

**Status:** designed, not built. Build it when you want to change routing or a role prompt and
real runs can't tell you whether the change helped, or before a big change to `run-task` or a
harness's `run.sh`.

**Goal:** a change to `config/routing.json`, a role prompt or a factory script is backed by eval
numbers: the same frozen tasks, run before and after.

**Frozen** means fixed for good: the same task file, the same starting commit and the same
hidden tests on every run, so the configuration is the only thing that differs between two runs.
**Hidden tests** are tests the implementer never sees. They aren't in its worktree and are copied
in only after the run, to score it, so a model can't pass by writing weak tests of its own.

**Build:**

- **A fixture product**, owned by the factory but in its own repo next to it (for example
  `~/factory-model-evals`), not in `factory-model`. Two reasons: the sandbox mounts the whole
  factory read-only into every worker, so hidden tests inside it wouldn't be hidden; and a
  product's code doesn't belong in the factory (`AGENTS.md`, rule 1). The fixture meets the
  product contract like any product (`AGENTS.md`, `scripts/verify`, `toolchain.Containerfile`),
  with a small stack that verifies fast, such as Python with `pytest`.
- **About 3 frozen tasks** in `evals/<id>/` of the fixture repo: `task.md`, `base` (the commit to
  start from) and `hidden/` (the tests). Pick tasks that exercise the factory, not just the model:
  - a plain task, for pass rate and cost;
  - a task whose existing tests contradict the obvious implementation, so verify fails first and
    the fix loop and escalation run (see `docs/todo.md`);
  - a task with a trap the reviewer should catch.
  Hidden tests call only names the task file fixes (classes, signatures, error types).
- **`bin/eval [--routing <file>] <evals-repo>`**: for each eval, a worktree at `base` on a
  branch `eval/<run>/<id>`, then `run-task` with that routing (`ROUTING=<file>`, which
  `bin/agent-run` already reads), then the hidden tests copied in and `scripts/verify` run in the
  sandbox, offline: pass or fail. It prints `bin/metrics` over the eval run with the score added,
  and removes its worktrees and branches. Decide when you build it whether evals skip the
  reviewer: the hidden tests are the score, and the reviewer mostly adds cost.
- **Product evals (optional, later):** the fixture tells you whether the factory works, not
  which model is cheapest for your product. "The cheapest implementer that passes" depends on
  the product's stack and difficulty. For routing decisions about one product, make evals from
  its finished tasks in the same format, in a repo next to the product: the commit before the
  task was merged, the task file, and its tests tightened where the review found gaps.

**Try it:** run the evals with two implementer models, or with the same model on two harnesses.
Keep whichever wins on cost per passed task.

**Done when:** a change to `routing.json` or a role prompt is backed by eval numbers.

---

## Module 10: Review and merge, where you stop typing git commands

**Status:** built. The local forge is tested end to end with stubbed agents, and ran with real
agents on a product task: picked in `bin/review`, sent back with remarks, reworked in the
implementer's session two days later, and through the AI review's fix loop. That run found that
the reviewer didn't see your remarks (fixed below). The GitHub forge is tested with a stubbed
`gh` and a local bare repo as the remote, not yet against GitHub (`docs/todo.md`).
The scripts are in the repo, not copied here: `bin/forge`, `bin/rework`, `bin/review`,
`forges/`, and the changes to `bin/run-task`, `bin/fan-out`, `bin/collect`, `bin/metrics` and
`bin/start`. The contract is `docs/forge/forge-contract.md`.

**Goal:** you review a finished task in one place, and the factory does the rest. On a local
product that place is `bin/review`; on a product hosted on a forge (GitHub, later GitLab or
Bitbucket) it is the forge's pull request. You either approve, and the branch is merged, `main`
is verified and the worktree and branch are cleaned up; or you write remarks, and the implementer
reworks the same branch, in the same session, until you approve. Until now this meant visiting
the product, running `git diff`, rebasing, merging and removing worktrees by hand, and there was
no way to send your remarks back at all: the only path was rewriting the task file and starting
over (Module 7, orchestrate step 4).

**A task is ready for review** when it ended green / approve (Module 5) and the forge's `submit`
has run: on a forge, that means the pull request exists; locally, the branch exists. You look at
nothing before that point. After a rework, green is enough: you have reviewed the task before, so
when the AI reviewer objects to what your remarks asked for, you decide, not the reviewer.

### The flow

```
fan-out or bin/rework ─► run-task ─► green/approve ─► submit.sh ─► ready for review

you review:  local: bin/review (summary, then the diff)   forge: the pull request
  approve  ─► local: merge.sh        forge: you merge in the UI, bin/review sync sees "merged"
           ─► verify main, remove the worktree and the branch
  remarks  ─► local: $EDITOR         forge: a review (Comment or Request changes), bin/review sync
           ─► user-review-N.md in the task's run dir
           ─► bin/rework ─► run-task --rework ─► ... ─► submit.sh again ─► ready for review
  re-queue ─► local: re-queue        forge: close the pull request
           ─► the task file or the spec was wrong: orchestrate triages it (Module 7, step 4)
```

Remarks go to the branch by default. Where a remark belongs depends on where the defect is:

| Your remark means | Where it goes | How |
|---|---|---|
| The code doesn't do what the task says, or does it badly (the usual case) | the branch | remarks → `bin/rework` |
| The task file was wrong or missed a constraint | the task file, a `tasks: <id>: ...` commit on `main` | re-queue / close the PR → orchestrate |
| The requirement itself changes | the spec, then re-plan the affected tasks | a planning session, not this tool |

No skill sits between your remarks and the implementer: routing them is mechanical, and a model
rewriting them for another model only loses detail. The implementer reads your words.

### Build

1. **`factory.properties`: which forge a product uses** (product contract, Step 6). A
   `key=value` file at the product root; without it, the forge is `local`:
   ```properties
   # factory.properties (optional; the defaults are shown)
   forge=local          # local | github
   forge.remote=origin  # the remote that submit pushes to (not used by local)
   ```
   - Read from `main`, else from `<product-dir>-factory/` (`bin/lib/product.sh`), so a branch can't change where its
     own pull request goes.
   - **Parsed, never `source`d:** sourcing would run product-repo content as code on the host,
     outside the sandbox, and agents write to the product repo. A strict parser accepts only
     `key=value` lines, comments and blank lines (`bin/lib/properties.sh`, shared with
     Module 11). The parser only parses: each reader asks for its own keys with a default and a
     value pattern, and ignores the rest, so a new module adds keys without touching the others.
     `bin/forge` stops on a value outside its pattern and on an unknown forge.
   - **No credentials or machine paths.** The product repo is shared between machines and
     people; how this machine authenticates to the forge belongs to the machine (factory
     contract): a `git push` and the forge's CLI that already work on the host.
   - The product chooses a forge; it never provides one. Forge code runs on the host, so it
     lives in the factory.
   - **`bin/forge`** reads the file and runs the forge's scripts: `bin/forge name|remote
     <product-dir>`, and `bin/forge <submit|status|remarks|merge|discard> <product-dir> <task-run-dir>`.
     Nothing else in the factory knows which forge a product uses. `fan-out` calls
     `bin/forge name` before a batch, so a broken file stops it before anything runs.

2. **The forge contract and `forges/<name>/`.** A new kind of plug-in, next to `harnesses/` but
   separate from it: `harnesses/` wraps harnesses, `forges/` wraps git hosts. Everything specific to one
   forge (CLI, API, auth checks) lives only in `forges/<name>/`, the same rule as `AGENTS.md`
   rule 2 for harnesses. `docs/forge/forge-contract.md` defines five scripts, each taking
   `<product-dir> <task-run-dir>` (the run dir holds `worktree`, `REPORT.md` and the reviews; the
   task id is its basename):

   | Script | Does | Prints | local | github |
   |---|---|---|---|---|
   | `submit.sh` | makes the task reviewable; idempotent, so a rework calls it again | the review's URL, or nothing | nothing to do | push `factory/<id>`, create or update the PR |
   | `status.sh` | asks where the review stands | one of `unsubmitted` (not ready for you: running, red, or not approved before your first review), `pending`, `changes-requested`, `approved`, `merged`, `closed` | from the branch, the run's result and what `bin/review` recorded | the PR's state and reviews |
   | `remarks.sh` | the remarks not processed yet, as Markdown | the remarks, or nothing | reads the file you wrote in `$EDITOR` | the reviews not taken yet ("Comment" or "Request changes") and their line comments (as `file:line`) |
   | `merge.sh` | merges an approved task into `main` | nothing | rebase onto `main`, then one commit `factory: <id>` on `main` (a squash, as on a forge), recorded as `merged=<sha>` in `forge-state` | exits 3: you merge in the forge's UI |
   | `discard.sh` | frees a closed task's id for a re-queue | what it removed | nothing | deletes `factory/<id>` from the remote, with the lease of the last push |

   Rules for every forge:
   - Push only `factory/<id>`, and force only with an explicit lease
     (`--force-with-lease=refs/heads/factory/<id>:<last pushed>`, empty the first time, so the
     branch must not exist yet). Never touch `main`.
   - `submit.sh` refuses when local `main` has commits the remote's `main` doesn't: the pull
     request would include them. Push `main` first (the orchestrator commits task-file rewrites
     there and never pushes).
   - `submit.sh` refuses to push when the remote already has `factory/<id>` and this run dir has
     no record of pushing it (`forge-state`): someone else, on another machine, runs a task with
     the same id. It says so, and the two of you settle who runs it.
   - `status.sh` reports on one task. Listing many is `bin/review status`'s job (item 5), so no
     forge has to implement it.
   - Remarks are anyone's "Request changes", and the pull request author's "Comment". The
     factory opens the pull request as you, and GitHub doesn't let you approve your own pull
     request ("Pull request authors cannot approve their own pull requests") or, as far as we
     know, request changes on it, so your "Comment" must count. Someone else's "Comment",
     approvals and conversation comments are discussion, so a discussion on a pull request never
     starts an implementer. On your own pull request, merging is the approval.
   - Record the last processed review in `$RUNDIR/forge-state`, so asking twice gives nothing
     new. `forges/state.sh` gives every forge `state_get` and `state_set` for it.
   - All forge calls run on the host. The forge's token is never in `config/sandbox-env`, and
     the agents can't push anyway (the `git push` guard, Module 2).

3. **`run-task --rework <worktree> <task-file> <run-dir> <remarks-file>`.** The same loop as a
   first run, on new input: it saves the remarks as `user-review-N.md` (N counts your rounds),
   then runs the implementer with them, verifies, fixes, escalates and has the result reviewed
   (Modules 3 and 5). It reuses `work`, `head_ok` and `review`; it doesn't copy them.
   - The implementer continues its session, so it remembers the task. `run-task` records which
     worker ran last (`implementer` or `implementer-strong`) in the run dir; the rework continues
     that one.
   - The prompt: the user reviewed the change and asks for these changes; fix each one (don't
     weaken the tests), answer the questions under a `Review answers` section in `REPORT.md`,
     then the remarks verbatim.
   - The AI reviewer gets your remarks too: its brief adds `User review: <files>`, and its role
     says the remarks amend the task and win where they conflict with it. Without this, the
     reviewer judges the reworked change against the original task file and has your change
     reverted as unrequested scope.
   - Remarks decide *what* the change does, the reviewer still judges *how*: a bug, test gap or
     rule break in the code that carries out a remark is a finding like any other, and the
     implementer fixes it while keeping the remark. Only when a remark itself causes a problem
     does the reviewer name the remark in a finding and the implementer explain the conflict
     under `Review answers`; you decide. Such a task comes back to you even though the reviewer
     objects: `bin/review` labels it `[AI reviewer objects]`, and on a forge the pull request's
     body starts with that warning.
   - The AI review rounds keep counting (`review-4.md` after `review-3.md`). `status` and
     `verdict` are removed when the rework starts (the task shows as running) and written with
     its result; `calls.log` keeps every call.
   - `run-task` also copies the task file to `$RUNDIR/task.md`, so `bin/rework` and the forges
     need only the run dir, wherever the factory lives.

4. **`bin/rework <run-dir>...`**, the counterpart of `fan-out` for existing worktrees: for each
   task, `remarks.sh`, then `run-task --rework` in the background (a lock in the run dir skips a
   task that is running already; no new remarks skips it too), wait for all, then
   `submit.sh` for each one that ended green, even if the AI reviewer still objects (its last
   review shows in `bin/review` and the pull request). The output goes to `rework-<n>.log`.
   - The agents need the secrets, so it refuses to start unless it runs under `bin/start`
     (which now exports `FACTORY_STARTED`), before taking any remarks. `bin/rework --check`
     checks only that; `bin/review` uses it before you type remarks.
   - If `run-task` fails before saving the remarks, they're kept as `remarks-unsent-<n>.md`: the
     forge has already marked them as taken.
   Red or `changes-needed` results are left for `collect` and orchestrate, as after `fan-out`.
   `fan-out` calls `submit.sh` the same way after `run-task`, so a first run ends with a pull
   request too.

5. **`bin/review`**, three modes. All of them work only on **this machine's tasks**: a
   `factory/<id>` branch in the local product repo with a run dir in `runs/` whose `worktree`
   file points into `<product-dir>-wt/`. The local run dirs are the source of truth, never the
   forge's list of branches or pull requests: when several people push to the same remote, their
   `factory/*` branches and pull requests are theirs to review and run, and this machine never
   sees them. A local `factory/<id>` branch without a run dir (deleted, or made by hand) is
   listed as `no run dir` and never acted on.
   - **`bin/review status [product-dir] [all | <id> | factory/<id>]`** (any forge, read-only;
     default `all`): one line per task: id, `status.sh`'s answer, the run's status / verdict,
     your review rounds so far, whether a rework is running, and the pull request's URL. It
     calls `status.sh` once per task; with a handful of tasks that's fast enough, and it keeps
     the forge contract to one task at a time.
   - **`bin/review [product-dir]`** (local forge, interactive): lists the tasks ready for
     review, using the `select` builtin. For the one you pick, it prints the `collect` summary
     first (`bin/collect <task-run-dir>`, then the AI reviewer's last review), then the diff
     (`git diff main...factory/<id>`) in your pager, then asks:
     - **approve:** `merge.sh`, verify `main` in a detached worktree through `bin/sandbox --net
       none` (orchestrate step 7), then remove the worktree and `git branch -d factory/<id>`. A
       red `main` is reported with its `verify.log`. The product checkout must be clean and on
       `main`. A worktree with changes besides `REPORT.md` is left in place, with its branch.
     - **remarks:** opens `$VISUAL` or `$EDITOR` (default `vi`) on an empty file; what you save
       becomes `remarks.pending.md`, which the local forge's `remarks.sh` hands over. Then it
       starts `bin/rework` in the background and returns. An empty file sends nothing.
     - **re-queue:** records `decision=closed` in `forge-state` and tells you to run orchestrate, which rewrites the task
       file (the branch's work is kept as `abandoned.patch`).
     - **skip.**

     It doesn't force you to page through every file: a script can't know what you read. It
     only offers *approve* after the diff has been shown.
   - **`bin/review sync [product-dir]`** (any forge): for each of this machine's tasks,
     `status.sh`, then:
     - `changes-requested` with new remarks: `remarks.sh` → `bin/rework`, which pushes to the
       same branch; `submit.sh` adds a comment "addressed in `<sha>`" with `REPORT.md`'s
       `Review answers`;
     - `merged`: on a forge, `git pull --ff-only <remote> main` (the checkout must be clean and on
       `main`, or it says so and skips the verify); verify `main` once for all merged tasks; then
       remove each worktree and branch. A squashed branch isn't an ancestor of `main`, so it's
       deleted with `-D`, but only after `status.sh` said `merged`. On the local forge, `merged`
       here means you merged by hand;
     - `closed`: `discard.sh` (on GitHub it deletes the remote branch, so the id can be
       re-queued and submitted again), then listed for orchestrate;
     - a task still running: skipped;
     - anything else: printed.

     It exits 1 when something needs you: a red `main`, a `main` it couldn't update, or a
     rework that couldn't start. It also exits 1, saying so, when another `bin/review sync` or an
     approve in `bin/review` is running for the product: both hold a lock per product
     (`factory-review.lock` in the product's git dir) while they merge, verify `main` and clean
     up, so a timer's pass (Module 11) and you can't do it to the same task at once. A rework it
     starts in the background doesn't hold the lock.

     There are no webhooks to a local machine, so something has to run `sync`: you, or
     orchestrate's loop. Later a host timer (cron, a systemd timer) can, which keeps it the same
     for every harness.

6. **`forges/github/`**, through the `gh` CLI on the host (`gh auth status` must succeed: factory
   contract, Step 9). `lib.sh` sets `GH_REPO` (`HOST/OWNER/REPO`) from the remote's configured
   URL, so `gh` works on the right repository whatever the current directory. The commands were
   checked against the `gh` manual and GitHub's REST docs:
   - `submit.sh`: always rebases onto `<remote>/main` first (simpler than detecting whether the
     repository requires up-to-date branches; a conflict stops it, and nothing is pushed); pushes
     with the lease; `gh pr create --base main --head factory/<id> --title "factory: <id>"
     --body-file`, which prints the URL (the number is its last part), or `gh pr edit <n>
     --body-file` when the PR exists. The body: `REPORT.md`, the AI reviewer's last review and
     the usage line (`bin/metrics --summary`). `REPORT.md` stays out of the commit (Module 5),
     so the body is where it shows. After a rework, `gh pr comment` "Addressed your review in
     `<sha>`" with `REPORT.md`'s `Review answers`.
   - `status.sh`: `gh pr view <n> --json state,reviewDecision`: `MERGED`, `CLOSED`; while open,
     `changes-requested` if a `CHANGES_REQUESTED` review, or a `COMMENTED` one by the pull
     request's author (`gh pr view <n> --json author`), is newer than the last one taken
     (`gh api --paginate repos/{owner}/{repo}/pulls/<n>/reviews`), else `approved` or `pending`.
     It doesn't use `reviewDecision` for changes: GitHub keeps it at `CHANGES_REQUESTED` until
     you review again, after the rework is done too.
   - `remarks.sh`: each such review not taken yet, its body
     (`.../reviews/<id>`) and its line comments (`.../reviews/<id>/comments`, as
     `` `path:line`: comment ``).
   - The guard on `main` is the factory's own: agents never get push credentials, and the
     scripts push only `factory/<id>`. Branch protection (require a pull request) adds a guard
     against a mistake in the scripts where the plan offers it; GitHub Free has none for private
     repositories, and an approving review can't be required when you are the only reviewer.

   **API through a CLI, not MCP.** Pushing, opening a PR and fetching reviews are fixed steps;
   through MCP each would be a model call (cost, delay, no guarantee it runs the same way twice),
   configured differently in every harness, with the forge's write access handed to an agent.
   GitLab would use `glab`; Bitbucket has no official full CLI, so `curl` on its REST API. Build
   those when a product needs them: implement the five scripts, nothing else changes.

7. **Skills.**
   - **orchestrate:** step 6 (report) lists the tasks ready for review with their PR links, or
     "run `bin/review`", instead of merge commands; step 7 (after the merge) becomes `bin/review
     sync`. A new triage case: a task re-queued from `bin/review` or whose PR was closed. Read its
     `user-review-*.md` and decide between the task file (rewrite and re-queue) and the spec (to
     the user).
   - **retro:** also reads `user-review-*.md` in the runs. Your remarks are about the product,
     so a rework is **not** a factory-log line by itself. Retro decides per cause whether the fix
     belongs to the product (`AGENTS.md`, spec, tests) or the factory (the reviewer missed it,
     `plan` didn't ask), often both, and writes a log line, in factory terms, only for a factory
     cause.

**Also changed:** `bin/collect` takes a task run dir as well as a fan-out run, says "ready for
your review" for green / approve, and shows the review's URL and a running rework.
`bin/metrics --summary` prints the one-line usage that `collect` and pull requests show. The
glob for AI reviews is `review-[0-9]*.md` everywhere, so `review-brief.md` never counts as one.
Docs: the product contract (Step 6, `factory.properties`), the forge contract, `AGENTS.md`
(forge specifics only in `forges/`), the factory contract (Step 9, forge sign-in),
`operating-the-factory.md` (section 6, "Review and merge"), the run artifacts and the story →
merge diagram in `how-the-factory-works.md`, the Module 0 tree and `bin/check-factory`
(`forges/local`).

### Harness-specific steps

None. Nothing in this module calls a model except through `run-task`, which already works with
every harness. Forge specifics live in `forges/<name>/`.

**Try it:** locally, run a batch, approve one task in `bin/review` and send another back with a
remark it can't miss (rename a function, add a test case). Check that the rework continued the
implementer's session and that `user-review-1.md` is in the run dir. On GitHub, do the same from
the pull request, then run `bin/review sync` twice: the second run must do nothing.

**Done when:** a batch goes from `fan-out` to merged and cleaned up without a git command typed
by you, including one round of your own remarks, on the local forge and on GitHub.

---

## Module 11: Issue tracker, where the board drives the factory

**Status:** built, and tested against a stub tracker and stub agents; not yet run end to end on
Linear with a real product and real agents. The contract is
`docs/tracker/tracker-contract.md`.

**Goal:** you work on a board, not in a session. You write or approve a story, approve the tasks
the planner made, and merge the pull requests; the factory does everything between those moves.
Until now every story needed an interactive session: the spec and plan skills to write it, and
the orchestrate skill to run its batches and bring back what needed you.

**What changes in who owns what.** With a tracker, the tracker is the source of truth for stories
and tasks: a story's body is the spec, a task's body is the task file. The product's
`docs/specs/` isn't used, and nothing is synced between the two. The factory is the tracker's
client: it reads the board and writes to it through the tracker's API, and the tracker never
calls the factory, apart from an optional wake-up (item 6). Without a tracker (`tracker=none`)
nothing in this module applies, and the skills work as before.

### The flow

```
you:      write a story (or run the spec skill, which writes it)        story: open
you:      move it to todo                                               story: todo
factory:  headless planner reads the story and the code
          ├─ questions ─► comment, story: blocked ─► you answer, move it to todo
          └─ tasks ─► bin/tracker publish: one child per task            story: refined
you:      read the tasks in the tracker
          ├─ comment, move the story to todo ─► the planner revises them
          └─ move the story to in-progress                              story: in-progress
factory:  for each task whose depends_on are merged, in batches by touches:
          export the task, fan-out                                       task: in-progress
          ├─ green / approve ─► submit ─► comment with the PR link       task: in-review
          └─ red, changes-needed, error, questions ─► comment            task: blocked
you:      review the pull request (Module 10)
          ├─ request changes ─► rework                                   task: in-progress
          ├─ merge ─► verify main, clean up                              task: done
          └─ close ─► comment                                            task: blocked
factory:  every task done or canceled                                   story: done
```

The statuses, and exactly who moves an item along which transition, are in the contract, Steps 2
and 3. Your approvals are column moves: `open` → `todo` approves the story, `refined` →
`in-progress` approves its tasks, and merging approves the code. The factory never merges.

### Build

1. **`factory.properties`: which tracker a product uses** (product contract, Step 6):
   `tracker=none|<name>`, `tracker.project=<id>` (where new tasks go), and `tracker.parent-type` and
   `tracker.child-type` where the tracker has issue types. Read with `bin/forge`'s parser,
   `bin/lib/properties.sh` (built), with `bin/tracker`'s own patterns: `tracker.project` may
   contain `/`. Keys only one tracker uses are checked by that tracker.

2. **The tracker contract and `trackers/<name>/`.** A third kind of plug-in, next to `harnesses/`
   and `forges/`. Six scripts (`items`, `read`, `write`, `move`, `comment`, `comments`), each
   doing one call or a few, with no logic of its own beyond mapping the tracker's statuses, keys
   and bodies to the contract's. `AGENTS.md` rule 2 covers `trackers/` the same way it covers
   `forges/`. `bin/tracker name|<op> <product-dir>` (built) reads the tracker's keys, exports
   `PRODUCT`, `TRACKER_PROJECT`, `TRACKER_LABELS_ALL`, `TRACKER_LABELS_ANY`, `TRACKER_ASSIGNEE`
   (the product's `tracker.labels.*` and `tracker.assignee`: which items the factory sees,
   contract Step 2) and `TRACKER_STATE`, and runs `trackers/<name>/<op>.sh`; nothing
   else in the factory knows which tracker a product uses.

3. **Headless planning: `roles/planner.md`** (built). The plan skill's steps 1, 2, 4 and 5 as a
   role prompt for the `planner` role in `config/routing.json` (tools: read, search and write; no
   shell), without the conversation. `sync` runs it through `bin/agent-run`, in a detached
   worktree of `main` (removed afterwards), with a prompt holding the story's key, an `Output:`
   directory in the plan's run dir (`runs/plan-<story>/<n>/plan/`), and the sections `## Story`
   (its body), `## Current tasks` (on a re-plan, their bodies as they are now) and `## Comments`
   (taken from the story and its tasks). It writes:
   - `<id>.md`, one task file per task: a `# ` title, then `id:`, `story: <key>` (in place of
     `spec:`), `depends_on:` and `touches:`, ids as in the contract, Step 5. On a re-plan a task
     that stays keeps its id, so `publish` updates it in place;
   - or `QUESTIONS.md`, when the story leaves open a decision a task depends on. A planner
     that guesses instead produces tasks you have to reject, so the role says to ask.

   Its final answer (the decisions it made that the story didn't, and the tasks whose `touches`
   overlap) goes to `planner.out.md`. `sync` publishes the plan and posts that answer on the
   story, or posts the questions. The planner never sees the tracker. It doesn't call the scout:
   it runs in a sandbox already, and reads the code itself.

   **Dependency changes.** The plan skill lands them on `main` before the tasks run (Module 4),
   which needs you. Until a task can change dependencies itself (a worker image built from the
   task's worktree before verify, switched on by a `rebuild_image: true` task field; not built),
   the planner lists them in `QUESTIONS.md` and the story goes to `blocked`: you land them on
   `main` and move it back to `todo`.

4. **`fan-out` takes exported task files** (built). A task file is a path in the product repo,
   committed on `main`, as before, or an absolute path to a file outside it: `sync` writes each
   task's body to `<id>.md` and passes that. Either way `fan-out` copies the task to
   `runs/<timestamp>/<id>.md`, next to the task's run dir, and `run-task` gets that copy, which
   also takes the absolute path. The copy is what the task runs from, so an edit to the task in
   the tracker or on `main` doesn't reach a running task. It is outside the run dir, which is the
   only writable mount, so the agent can read it but can't change it, and it is not in the
   worktree, so nothing has to keep it out of the commit. The checks for a duplicate id, an
   existing branch or worktree stay. `bin/rework` reads the copy's path from the run dir's `task`
   as before; the reviewer gets the same path.

5. **`bin/sync <product-dir>`: the factory's loop** (built). A script, not a skill (design rule
   2): the planner is the only model it adds, apart from the agents `fan-out` and `bin/rework`
   already run. Run it through `bin/start`, like `bin/rework`; the timer runs it (factory
   contract, Step 10). Under a lock per product (`flock` on `runs/sync/<product>/sync.lock`; a
   second pass exits at once), it runs the forge's pass, then the board's:
   - **The forge:** `bin/review sync` (Module 10), when the product has `factory/*` branches, with
     `REWORK_DETACH=1` so reworks start in the background instead of holding the pass.
   - **The board:** `bin/tracker sync <product-dir>` (`bin/lib/tracker/sync.sh`), when
     `factory.properties` names a tracker; `--no-new` when the forge's pass failed or `main` is
     red, so no new task starts.

   Each side can be paused on its own: `bin/sync pause|resume <product-dir> [forge|tracker]`
   (both by default) keeps a `forge.paused` or `tracker.paused` file in `runs/sync/<product>/`.
   The forge paused: `bin/review sync` doesn't run, and the board's pass gets `--no-forge`: it
   doesn't ask the forge (tasks waiting on a review keep their status) and starts no task, since
   a task ends by submitting to the forge; planning goes on. The tracker paused: the forge's pass
   runs (reworks, merges), the board is left alone, and the first pass after resume catches up,
   since it works out each task's status from its run, not from events. Both paused: an empty
   pass, silent unless run from a terminal, so a timer's log doesn't fill up.

   The board's pass, in this order:
   1. Each task in `in-progress` or `in-review` that the factory started (it has a `run`): merged
      (git, not the status) → `done`; a rework running → `in-progress`, with a comment; submitted
      and waiting for you → `in-review`, with the review's link; review closed → `blocked`;
      anything else (red, the AI reviewer objects, or the batch ended without running it) →
      `blocked`, with `bin/collect`'s summary or the batch log's end.
   2. Each story in `todo` with no plan running: `bin/tracker plan` in the background, detached
      (`bin/lib/tracker/plan.sh`). It builds the planner's prompt (the story, the current tasks,
      the comments not given to a planner yet), runs the planner (item 3), then publishes, posts
      the planner's notes and moves the story to `refined`; or posts `QUESTIONS.md` and moves it
      to `blocked`. A failed plan is posted too and goes to `blocked`, so sync never retries it in
      a loop. The plan moves the story only if it is still `todo`. A story in `todo` whose tasks
      have started isn't planned again: `publish` would cancel them.
   3. Each task in `todo` that has a branch or worktree from an earlier attempt (you moved it from
      `blocked`): `bin/cleanup` (the work goes to `abandoned.patch`).
   4. Each story in `in-progress`: the batch. Tasks in `todo` whose `depends_on` are all merged
      (git, not the status) or are `done` stories, with no `touches` overlapping a task in
      `in-progress` or `in-review` (not merged yet, so its files would conflict) or one started
      now, up to 3 in `in-progress` per product. Each is written to
      `runs/tracker/<product>/tasks/<id>.md`, with the comments on it not taken yet appended as
      `## Comments from the user` (on a retry, your answers), moved to `in-progress`, and the
      batch goes to `fan-out` in the background with `FANOUT_RUN` set, so its run dir is known up
      front; `runs/<timestamp>.exit` holds fan-out's exit code when it ends.
   5. Each story in `in-progress` whose tasks are all `done` or `canceled`: `done`. `main` was
      verified when each task merged.

   It keeps its own state next to the tracker's (contract, Step 6): `plan` (a story's latest plan
   run dir) and `run` (a task's latest run dir). A second pass with nothing new on the board does
   nothing.

   **Interrupted runs resume.** Whoever starts a background run takes an `flock` on its lock
   file before starting it, and the run inherits the lock (`bin/lib/lock.sh`): a plan's
   `running.lock`, a batch's `runs/<timestamp>.lock`, and each task's `running.lock`, held by
   `fan-out` or `bin/rework` while the task runs. The kernel drops a lock when its holders die,
   reboot included, so a run that is neither alive nor finished died. The next pass starts it
   again, without moving anything: a story still in `todo` is planned again (the comments the
   dead plan was given are still kept); a task still in `in-progress` is cleaned up and run again
   from `main`, with a comment; a rework is run again with the same remarks (`bin/rework
   --resume`, which `bin/review sync` calls for any product, with or without a tracker).

   **No model triage in this version.** Interactively, orchestrate rewrites a failed task's file
   and re-queues it once on its own (Module 7, step 4). Here every failure goes to `blocked` and
   you decide: edit the task in the tracker and move it to `todo`, or cancel it. Headless triage
   is a later step, once the factory log shows which failures it could have fixed alone.

6. **Triggers** (built: a crontab line). `sync` is safe to run at any time, so anything can start
   it: you, a host timer, or a webhook receiver on a host the tracker can reach (a VM or a
   self-hosted CI runner). A receiver only checks the webhook's signature and runs `sync`; it never
   acts on the payload (contract, Step 7). None of this is in the factory: it's how the machine is
   set up. The timer is one crontab line per product, every 5 minutes, through `bin/start`
   (factory contract, Step 10). Cron, not a systemd user timer: it runs after a reboot without a
   login or linger, and works the same on macOS. A headless timer is also why the forge's token
   goes in the secrets file (`GH_TOKEN`): `gh`'s default keyring is locked until you log in
   (factory contract, Step 9). `sync` dates its own lines, so the log shows when each thing
   happened, and an idle pass writes nothing. **Not supported:** ephemeral CI runners. Run dirs,
   worktrees, tracker state and the implementer's session for a rework all live on the machine
   between passes.

7. **Skills** (built). Each checks `bin/tracker name` first.
   - **spec:** with a tracker, it ends with `bin/tracker write` of the story (it starts `open`)
     instead of a file in `docs/specs/`. That's the path for a story that isn't written yet: you
     talk it through, it lands on the board, and from there it's the same flow.
   - **plan:** with a tracker, step 6 runs `bin/tracker publish` instead of committing, and moves
     the story to `refined`. For a story you'd rather plan in a conversation than through `todo`.
     It plans only a story in `open`, `blocked` or `refined` (in `todo` the factory is planning it),
     writes the task files to `runs/plan-<story>-session/`, and never calls `comments`, which
     would hide the comments from the headless planner.
   - **orchestrate:** with a tracker, it says the board and `sync` run the story, and stops.
   - **retro:** also reads the plans (`runs/plan-<story>/<n>/`: the brief with your comments,
     the questions, the notes; several plans of one story are re-plans) and the copy each task ran
     from (`runs/<run>/<id>.md`), whose `## Comments from the user` are your answers to a
     `blocked` task. It never calls the tracker. A planner failure goes to `roles/planner.md`, like
     a plan skill failure to the skill.

8. **The first tracker: Linear** (built, `trackers/linear/`). A story is a top-level Linear
   issue and a task a sub-issue of it (first built with stories as *projects*, whose keys were
   12-hex `slugId`s that made task ids and branches unreadable; moved to issues on 2026-12-27).
   Both are keyed by the issue's identifier (`TA-12`), their body is the description, their status
   one of the team's workflow states, so the team's workflow holds the statuses of both levels
   (contract, Step 2), and `move.sh` looks the state up in the issue's own team. Whether an issue
   is a story is its `parent` being empty: `items.sh` lists stories with `parent: {null: true}`
   and a story's tasks as its `children`, and refuses a key that isn't top-level. `items.sh`
   filters by label name (stories also by `tracker.labels.any` and by the issue's assignee for
   `tracker.assignee`), and `write.sh` looks the labels up by name and stops if one is missing.
   Linear reformats Markdown (escapes, blank lines) but keeps lines, which is all the contract
   asks. GitHub Issues with a Projects board reuses the
   forge's sign-in, but check first whether a board status change can trigger anything; if not,
   use labels as the statuses. Check every call against the tracker's official API docs when you
   build it, as for the forges.

**Also changed:** docs: the product contract (Step 4, `docs/specs/` only without a tracker; Step
6, the tracker keys and the board's status names), the factory contract (Step 9, tracker sign-in
and signing in unattended; Step 10, the timer), `operating-the-factory.md` (section 7, working
from the board, and the `bin/tracker` commands), `how-the-factory-works.md` (the story → merge
diagram from the board, `forges/` and `trackers/` in the layout), the Module 0 tree and
`bin/check-factory` (`trackers/`). `AGENTS.md` already has the tracker rule and the contract's
path.

### Harness-specific steps

None. The planner is a role like the others, called through `bin/agent-run`; tracker specifics
live in `trackers/<name>/`.

**Try it:** with a test project, write a small story, move it to `todo`, and wait for `refined`
(run `sync` by hand or from a timer). Comment on one task and move the story back to `todo`:
that task changes, the others don't. Move the story to `in-progress`, request changes on one pull
request and merge the others, then break one task's acceptance criteria on purpose so it ends
`blocked`. Run `sync` twice after each step: the second run must do nothing.

**Done when:** a story goes from `open` to `done` with you only moving cards, commenting and
reviewing pull requests: no session, no git command.

---

## Order and pacing

| Module | What you gain |
|---|---|
| 0–1 | The neutral factory, its harnesses, and an agent-ready product |
| 2 | Isolation and guards that work with any harness |
| 3 | **One runner, any model, done means verified (the foundation)** |
| 4–5 | Repeatable work orders and cross-model review |
| 6 | Real parallelism without chatting to each agent |
| 7 | An orchestrator, and a factory that improves itself |
| 8 | Metrics: what each run cost and where the effort went |
| 9 | Evals: routing and factory changes decided by numbers (postponed) |
| 10 | Review and merge in one place, locally or on a forge, with your remarks sent back to the implementer |
| 11 | The board drives the factory: stories and tasks in an issue tracker, your approvals as column moves |

Adding another harness later means following the "harness-specific steps" of each module for it:
a `harnesses/<name>/Containerfile`, a guard wrapper, `harnesses/<name>/run.sh` that meets the harness contract, and
`harnesses/<name>/metrics.sh`. Nothing in the neutral core changes.
