# Sourced by the files tracker's scripts. The board is a directory on this machine, beside the
# product repo and never in it: <product-dir>-factory/board/ (bin/lib/product.sh). One folder per
# item, in the folder of its status; moving an item's folder is moving its card:
#   stories/<status>/SHOP-3/description.md      the body; its title is its first "# " heading
#   tasks/<status>/SHOP-3-1/description.md      task 1 of story SHOP-3: the key holds the link
#   .../comments/*.md                           one file per comment, any name
# TRACKER_PROJECT is the keys' prefix (SHOP). The board holds one product and has no labels or
# assignees, so TRACKER_LABELS_ALL, TRACKER_LABELS_ANY and TRACKER_ASSIGNEE aren't used.
die() { echo "tracker files: $*" >&2; exit 1; }
. "$FACTORY_HOME/bin/lib/product.sh"
PREFIX=${TRACKER_PROJECT^^}
[[ $PREFIX =~ ^[A-Z][A-Z0-9]*$ ]] || die "tracker.project is the prefix of the board's keys: letters and digits (SHOP), not '$TRACKER_PROJECT'"
BOARD=$(product_aux "$PRODUCT")/board || die "$PRODUCT is not a git repo"

# The contract's statuses (Step 2), and the first line of every comment the factory posts (Step 5)
STATUSES=' open todo refined in-progress blocked in-review done canceled '
FACTORY_LINE='🏭 factory'

# every column a card can be moved to exists, also while empty
mkdir -p "$BOARD"/stories/{open,todo,refined,in-progress,blocked,in-review,done,canceled} \
         "$BOARD"/tasks/{todo,in-progress,blocked,in-review,done,canceled}
shopt -s nullglob

# item <key>: sets KIND (stories or tasks), KEY and DIR, the item's folder now. Keys may come back
# lowercased (shop-3). Call it directly, not in $( ), so that die stops the script.
item() {
  local found
  KEY=${1^^}
  if [[ $KEY =~ ^$PREFIX-[1-9][0-9]*$ ]]; then KIND=stories
  elif [[ $KEY =~ ^$PREFIX-[1-9][0-9]*-[1-9][0-9]*$ ]]; then KIND=tasks
  else die "not a key of this board: $1"; fi
  found=("$BOARD/$KIND"/*/"$KEY"/)
  [ ${#found[@]} -gt 0 ] || die "no item $KEY on $BOARD"
  [ ${#found[@]} = 1 ] || die "$KEY is in more than one status (copied instead of moved?): ${found[*]}"
  DIR=${found[0]%/}
}

# title_of <file>: its first "# " heading, on one line; nothing if it has none
title_of() { [ ! -f "$1" ] || sed -n '/^# /{s/^# *//;s/[[:space:]]*$//;p;q;}' "$1" | tr '\t\r' '  '; }
