# Sourced by the scripts that name a task's git branch. A task's branch is <prefix><id>, the prefix
# being the product's task.branch.prefix in factory.properties (default factory/task/), read from main
# like every key there. Change it only while no task branch exists: the factory sees only the
# branches that start with the prefix it reads now.
. "$FACTORY_HOME/bin/lib/properties.sh"

prefix_prop() {
  local v
  v=$(props_get "$1" "$2" '^[A-Za-z0-9._-][A-Za-z0-9._/-]*$') || return 1
  [[ $v != *..* && $v != *//* ]] || { echo "factory.properties: $1 has .. or //: '$v'" >&2; return 1; }
  printf '%s\n' "$v"
}

# branch_prefix <product-dir>: prints the prefix; letters, digits, . _ - and /, no "..", not
# starting with /, not empty
branch_prefix() {
  props_load "$1" || return 1
  prefix_prop task.branch.prefix factory/task/
}

story_branching() {
  props_load "$1" || return 1
  props_get story.branch.enable false '^(true|false)$'
}

story_branch() {
  local story task
  props_load "$1" || return 1
  story=$(prefix_prop story.branch.prefix factory/)${2,,} || return 1
  task=$(prefix_prop task.branch.prefix factory/task/) || return 1
  [[ $story != "$task"* ]] \
    || { echo "factory.properties: the story branch $story starts with task.branch.prefix $task, so it would be taken for a task" >&2; return 1; }
  printf '%s\n' "$story"
}

task_base() { cat "$1/base" 2>/dev/null || echo main; }

review_branch() { cat "$1/branch" 2>/dev/null || echo "$2$(basename "$1")"; }
