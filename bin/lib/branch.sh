# Sourced by the scripts that name a task's git branch. A task's branch is <prefix><id>, the prefix
# being the product's task.branch.prefix in factory.properties (default factory/), read from main
# like every key there. Change it only while no task branch exists: the factory sees only the
# branches that start with the prefix it reads now.
. "$FACTORY_HOME/bin/lib/properties.sh"

# branch_prefix <product-dir>: prints the prefix; letters, digits, . _ - and /, no "..", not
# starting with /, not empty
branch_prefix() {
  local v
  props_load "$1" || return 1
  v=$(props_get task.branch.prefix factory/ '^[A-Za-z0-9._-][A-Za-z0-9._/-]*$') || return 1
  [[ $v != *..* && $v != *//* ]] || { echo "factory.properties: task.branch.prefix has .. or //: '$v'" >&2; return 1; }
  printf '%s\n' "$v"
}

task_base() { cat "$1/base" 2>/dev/null || echo main; }
