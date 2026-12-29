#!/usr/bin/env bash
# Open and close dispatch tickets: one git worktree, one branch and one Rex tab
# per ticket. The supervisor skill (.claude/skills/r-dispatch) calls this; see
# docs/backlog/1-rex-dispatch.md for the design.
#
# Usage:
#   ticket.sh open  <project-dir> <slug> <brief-file> [short-title]
#   ticket.sh close <project-dir> <slug>
#
# The Rex session is the one labelled with the project folder's name. Every rex
# call passes -s, because cross-session commands without it fail with
# "not found" even when given a full block ID.

set -euo pipefail

WT_ROOT="${DISPATCH_WORKTREES:-$HOME/Documents/.worktrees}"
BASE="${DISPATCH_BASE:-main}"
PROMPT='以實作者模式讀 BRIEF.md 開工'

die() { echo "ticket: $*" >&2; exit 1; }
usage() {
  echo "usage: ticket.sh open  <project-dir> <slug> <brief-file> [short-title]
       ticket.sh close <project-dir> <slug>" >&2
  exit 2
}

need_project() {
  [ -d "$1" ] || die "no such project folder: $1"
  git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "not a git repo: $1"
  [ "$(git -C "$1" rev-parse --show-toplevel)" = "$(cd "$1" && pwd -P)" ] \
    || die "give the repo's top folder, not a subfolder: $1"
}

need_slug() {
  [[ "$1" =~ ^[a-z0-9][a-z0-9-]*$ ]] \
    || die "slug must be lowercase letters, digits and hyphens (it names the branch and folder): $1"
}

# Prints the session ID labelled $1, or nothing. Fails if several share it.
find_session() {
  local ids n
  ids=$(rex ls --json | jq -r --arg l "$1" '.sessions[] | select(.label == $l) | .session_id')
  n=$(printf '%s' "$ids" | grep -c . || true)
  [ "$n" -le 1 ] || die "$n Rex sessions are labelled '$1'; close or rename the extras, then retry"
  printf '%s' "$ids"
}

# Inside Rex, the supervisor's own session must be the repo's session, or the
# ticket tab would open somewhere the user is not looking.
need_own_session() {
  local self label
  [ -n "${REX_BLOCK:-}" ] || return 0
  self=$(rex whoami --json | jq -r '.session_id // empty')
  [ -n "$self" ] || return 0
  label=$(rex ls --json | jq -r --arg s "$self" '.sessions[] | select(.session_id == $s) | .label')
  [ "$label" = "$1" ] || die "you are in Rex session '$label', but tickets for this repo go to a session labelled '$1'. Run: rex session rename $1   (or dispatch from the '$1' session)"
}

cmd_open() {
  [ $# -ge 3 ] && [ $# -le 4 ] || usage
  local proj slug brief title name wt branch session exclude out
  proj="$(cd "$1" 2>/dev/null && pwd -P)" || die "no such project folder: $1"
  slug="$2"; brief="$3"; title="${4:-}"
  need_project "$proj"; need_slug "$slug"
  [ -f "$brief" ] || die "no such brief file: $brief"
  name="$(basename "$proj")"
  wt="$WT_ROOT/$name/$slug"; branch="t/$slug"
  [ ! -e "$wt" ] || die "worktree folder already exists: $wt"
  ! git -C "$proj" show-ref --verify --quiet "refs/heads/$branch" || die "branch already exists: $branch"
  git -C "$proj" show-ref --verify --quiet "refs/heads/$BASE" || die "no $BASE branch in $proj"

  need_own_session "$name"
  session="$(find_session "$name")"

  mkdir -p "$WT_ROOT/$name"
  git -C "$proj" worktree add -q -b "$branch" "$wt" "$BASE"
  cp "$brief" "$wt/BRIEF.md"
  exclude="$(git -C "$wt" rev-parse --path-format=absolute --git-common-dir)/info/exclude"
  mkdir -p "$(dirname "$exclude")"
  grep -qxF '/BRIEF.md' "$exclude" 2>/dev/null || echo '/BRIEF.md' >> "$exclude"

  if [ -z "$session" ]; then
    session=$(rex new "$name" -c "$proj" --json | jq -er '.session_id') \
      || die "worktree $wt is ready, but creating the Rex session failed"
    echo "created Rex session $name ($session)"
  fi

  out=$(rex window new -s "$session" "$slug${title:+ $title}" -c "$wt" --interactive \
        --env "DISPATCH_TICKET=$slug" --focus=false --json -- claude --name "$slug" "$PROMPT") \
    || die "worktree $wt is ready, but opening the Rex tab failed"

  echo "opened $slug"
  echo "  worktree  $wt"
  echo "  branch    $branch"
  echo "  session   $session"
  echo "  window    $(printf '%s' "$out" | jq -r '.window_id')"
}

cmd_close() {
  [ $# -eq 2 ] || usage
  local proj slug name wt branch session dirty win
  proj="$(cd "$1" 2>/dev/null && pwd -P)" || die "no such project folder: $1"
  slug="$2"
  need_project "$proj"; need_slug "$slug"
  name="$(basename "$proj")"
  wt="$WT_ROOT/$name/$slug"; branch="t/$slug"
  [ -d "$wt" ] || die "no worktree at $wt"
  git -C "$proj" show-ref --verify --quiet "refs/heads/$branch" || die "no branch $branch"

  dirty=$(git -C "$wt" status --porcelain)
  [ -z "$dirty" ] || die "worktree has uncommitted changes, nothing removed:
$dirty"
  git -C "$proj" merge-base --is-ancestor "$branch" "$BASE" \
    || die "$branch is not merged into $BASE, nothing removed"

  session="$(find_session "$name")"
  [ -n "$session" ] || die "no Rex session labelled '$name', so the ticket tab cannot be found; nothing removed. Rename the session back, or close the tab by hand and run: git -C $proj worktree remove $wt && git -C $proj branch -d $branch"
  for win in $(rex window ls -s "$session" --json \
      | jq -r --arg s "$slug" '.windows[] | select(.label == $s or (.label | startswith($s + " "))) | .window_id'); do
    rex window close -s "$session" "$win"
  done

  git -C "$proj" worktree remove "$wt"
  git -C "$proj" branch -q -d "$branch"
  rmdir "$WT_ROOT/$name" 2>/dev/null || true
  echo "closed $slug"
}

case "${1:-}" in
  open)  shift; cmd_open "$@" ;;
  close) shift; cmd_close "$@" ;;
  *)     usage ;;
esac
