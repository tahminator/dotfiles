#!/bin/zsh

# tlprune - remove tlg worktrees (~/github/{owner}/{repo}.wt.*)
#
# usage: tlprune [worktree|.]
#
#   tlprune                 every worktree
#   tlprune repo.wt.name    just that one (owner/repo.wt.name if the bare name is ambiguous)
#   tlprune .               the worktree you're currently inside
#
# lists them, asks for confirmation, then for each one:
#   - skips it if it has uncommitted or untracked changes (gitignored files don't count)
#   - kills its tlg tmux session
#   - git worktree remove
# branches are kept, so committed work is never lost.

GITHUB_DIR="$HOME/github"

die() {
  echo "$1" >&2
  exit 1
}

usage="usage: tlprune [worktree|.]"

[[ "$1" == (-h|--help) ]] && { echo "$usage"; exit 0; }
[[ $# -le 1 && "$1" != -* ]] || die "$usage"

self_dir=""
self_removed=""
if [[ -n "$1" ]]; then
  if [[ "$1" == "." ]]; then
    self_dir="$(git rev-parse --show-toplevel 2>/dev/null)" || die "Not in a git worktree"
    [[ "$self_dir" == "$GITHUB_DIR"/*/*.wt.* ]] || die "Not a tlg worktree (repo.wt.name): $self_dir"
    worktrees=("$self_dir")
  elif [[ "$1" == *.wt.* ]]; then
    if [[ "$1" == */* ]]; then
      worktrees=("$GITHUB_DIR/$1"(N/))
    else
      worktrees=("$GITHUB_DIR"/*/"$1"(N/))
    fi

    (( ${#worktrees} == 0 )) && die "No worktree named $1 in $GITHUB_DIR"
    if (( ${#worktrees} > 1 )); then
      echo "Multiple worktrees named $1, pass owner/$1 instead:" >&2
      for dir in "${worktrees[@]}"; do echo "  ${dir#$GITHUB_DIR/}" >&2; done
      exit 1
    fi
  else
    die "Not a worktree name: $1 (expected repo.wt.name, or . for the current one)"
  fi
else
  worktrees=("$GITHUB_DIR"/*/*.wt.*(N/))
fi

if (( ${#worktrees} == 0 )); then
  echo "No worktrees to prune"
  exit 0
fi

for dir in "${worktrees[@]}"; do
  session_name="${dir:h:t}/${dir:t}"
  session_name="${session_name//[.:]/_}"
  open=""
  tmux has-session -t "=$session_name" 2>/dev/null && open=" (tmux session $session_name open, killed on removal)"
  echo "  ${dir#$GITHUB_DIR/} [$(git -C "$dir" branch --show-current 2>/dev/null)]$open"
done

echo ""
read -r "response?remove ${#worktrees} worktree(s)? (y/n) "
[[ "$response" == [Yy] ]] || { echo "prune cancelled"; exit 0; }
echo ""

if [[ -n "$self_dir" ]]; then
  echo "pruning the worktree you're in - swap off it now"
  for i in 5 4 3 2 1; do
    printf "\r  %ds..." "$i"
    sleep 1
  done
  printf "\r       \r"
fi

skipped=()
for dir in "${worktrees[@]}"; do
  name="${dir#$GITHUB_DIR/}"

  if [[ -n "$(git -C "$dir" status --porcelain 2>&1)" ]]; then
    skipped+=("$name")
    continue
  fi

  if git -C "$dir" worktree remove "$dir"; then
    echo "removed $name"
    session_name="${dir:h:t}/${dir:t}"
    session_name="${session_name//[.:]/_}"
    tmux kill-session -t "=$session_name" 2>/dev/null
    [[ "$dir" == "$self_dir" ]] && self_removed=1
  else
    skipped+=("$name")
  fi
done

if (( ${#skipped} )); then
  echo ""
  echo "skipped (uncommitted changes or git refused):"
  for name in "${skipped[@]}"; do echo "  $name"; done
fi

if [[ -n "$self_removed" ]]; then
  echo ""
  echo "you were inside that worktree - cd elsewhere, e.g.: cd ${self_dir%.wt.*}"
fi
