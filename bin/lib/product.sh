# Sourced by the scripts that read a product's own files: AGENTS.md, scripts/verify,
# toolchain.Containerfile, factory.properties (product contract, "Where the files live"). Each one
# is read as committed on main, so a task's branch can't change it for itself; a file main doesn't
# have is read from <product-dir>-factory/, beside the repo, for a product whose history must not
# hold factory files. Only this file knows that directory. <dir> is the product or a worktree of it.

# product_aux <dir>: the directory beside the product's main checkout (it may not exist)
product_aux() {
  local common; common=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir) || return 1
  echo "$(dirname "$common")-factory"
}
on_main() { git -C "$1" cat-file -e "main:$2" 2>/dev/null; }

# product_file <dir> <name>: prints the file; returns 1, silently, when neither place has it
product_file() {
  local aux
  if on_main "$1" "$2"; then git -C "$1" show "main:$2"; return; fi
  aux=$(product_aux "$1") && [ -f "$aux/$2" ] || return 1
  cat "$aux/$2"
}

# product_place <worktree> <name>: a file that has to be in the worktree itself, at its usual path.
# One on main is there already. One from the directory beside the repo is copied in, replacing
# whatever an agent made of it (no diff would show that), and hidden from git through the clone's
# own info/exclude, so it never reaches a commit.
product_place() {
  local wt=$1 name=$2 aux common to
  on_main "$wt" "$name" && return 0
  aux=$(product_aux "$wt") || return 1
  [ -f "$aux/$name" ] || { echo "$name is neither committed on main nor in $aux/ (product contract)" >&2; return 1; }
  common=$(git -C "$wt" rev-parse --path-format=absolute --git-common-dir)
  mkdir -p "$common/info"
  grep -qxF "/$name" "$common/info/exclude" 2>/dev/null || printf '\n/%s\n' "$name" >> "$common/info/exclude"
  # this runs on the host: a symlink an agent left in the worktree must not lead the copy out of it
  wt=$(realpath "$wt"); to=$(realpath -m "$wt/$(dirname "$name")")
  [[ $to/ = "$wt"/* ]] || { echo "$wt/$(dirname "$name") leads out of the worktree" >&2; return 1; }
  mkdir -p "$to" && rm -rf "${to:?}/$(basename "$name")" && cp -p "$aux/$name" "$to/"
}
