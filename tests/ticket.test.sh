#!/bin/bash
# Tests for dispatch/ticket.sh against a throwaway repo and a fake rex.
# Run: bash tests/ticket.test.sh
SRC="$(cd "$(dirname "$0")/.." && pwd)"
TICKET="$SRC/dispatch/ticket.sh"
FAILS=0

check() { # name, condition-exit-code
  if [ "$2" -eq 0 ]; then echo "ok   $1"; else echo "FAIL $1"; FAILS=$((FAILS + 1)); fi
}

root=$(mktemp -d)
root="$(cd "$root" && pwd -P)"
export DISPATCH_WORKTREES="$root/wt"
export FAKE_REX_LOG="$root/rex.log"
export FAKE_REX_SESSIONS="$root/sessions.json"
export FAKE_REX_WINDOWS="$root/windows.json"
unset REX_BLOCK

mkdir -p "$root/bin"
cat > "$root/bin/rex" <<'EOF'
#!/bin/bash
echo "$*" >> "$FAKE_REX_LOG"
case "$1 ${2:-}" in
  "ls --json") cat "$FAKE_REX_SESSIONS" ;;
  "new "*) echo '{"session_id":"session:new"}' ;;
  "whoami --json") echo "{\"session_id\":\"$FAKE_REX_SELF\"}" ;;
  "window new"|"window ls"|"window close")
    [[ " $* " == *" -s "* ]] || { echo "Error: not found" >&2; exit 1; }
    case "$2" in
      new)   [[ " $* " == *" --interactive "* ]] || { echo "missing --interactive" >&2; exit 1; }
             echo '{"window_id":"window:t1","block_ids":["block:t1"]}' ;;
      ls)    cat "$FAKE_REX_WINDOWS" ;;
      close) ;;
    esac ;;
  *) echo "fake rex: unexpected: $*" >&2; exit 1 ;;
esac
EOF
chmod +x "$root/bin/rex"
export PATH="$root/bin:$PATH"

proj="$root/demo"
git init -q -b main "$proj"
git -C "$proj" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
brief="$root/brief.md"; echo "# BRIEF" > "$brief"
wt="$DISPATCH_WORKTREES/demo/fix-a"

sessions() { echo "{\"sessions\":[$1]}" > "$FAKE_REX_SESSIONS"; }
: > "$FAKE_REX_LOG"

# 1. A bad slug is refused before anything is created
sessions ''
"$TICKET" open "$proj" "Fix A" "$brief" >/dev/null 2>&1; rc=$?
[ $rc -ne 0 ] && [ ! -e "$DISPATCH_WORKTREES" ] && [ -z "$(git -C "$proj" branch --list 't/*')" ]; check "bad slug refused, nothing created" $?

# 2. Two sessions with the project's label: refuse before the worktree is made
sessions '{"session_id":"session:a","label":"demo"},{"session_id":"session:b","label":"demo"}'
"$TICKET" open "$proj" fix-a "$brief" >/dev/null 2>&1; rc=$?
[ $rc -ne 0 ] && [ ! -e "$wt" ] && ! grep -q '^window new' "$FAKE_REX_LOG"; check "duplicate session labels refused before any change" $?

# 3. Open with no session: worktree, branch, BRIEF, new session, tab
sessions ''; : > "$FAKE_REX_LOG"
out=$("$TICKET" open "$proj" fix-a "$brief" "修 A" 2>&1); rc=$?
grep -q "created Rex session demo" <<<"$out"; check "outside Rex, a new session is announced" $?
[ $rc -eq 0 ] && [ -f "$wt/BRIEF.md" ] && [ "$(git -C "$wt" branch --show-current)" = t/fix-a ]
check "open makes worktree on t/<slug> with BRIEF.md" $?
grep -q "^new demo -c $proj --json" "$FAKE_REX_LOG"; check "open creates the project session when missing" $?
grep -qF -- "window new -s session:new fix-a 修 A -c $wt --interactive --env DISPATCH_TICKET=fix-a --focus=false --json -- claude --name fix-a " "$FAKE_REX_LOG"
check "tab opened in that session, in the worktree, with --interactive, agent named after the slug" $?

# 4. BRIEF.md never shows up as a change, in the worktree or the main folder
[ -z "$(git -C "$wt" status --porcelain)" ] && [ -z "$(git -C "$proj" status --porcelain)" ]
check "BRIEF.md excluded from git" $?

# 5. Opening the same slug again is refused
"$TICKET" open "$proj" fix-a "$brief" >/dev/null 2>&1; [ $? -ne 0 ]; check "second open of same slug refused" $?

# 6. Open reuses an existing session
sessions '{"session_id":"session:a","label":"demo"},{"session_id":"session:x","label":"other"}'; : > "$FAKE_REX_LOG"
REX_BLOCK=block:me FAKE_REX_SELF=session:a "$TICKET" open "$proj" fix-b "$brief" >/dev/null 2>&1
! grep -q '^new ' "$FAKE_REX_LOG" && grep -q '^window new -s session:a fix-b -c ' "$FAKE_REX_LOG"
check "open reuses the session labelled with the project name" $?

# 6b. Inside Rex, in a session not labelled with the repo name: refuse, nothing created
sessions '{"session_id":"session:x","label":"ops"}'; : > "$FAKE_REX_LOG"
out=$(REX_BLOCK=block:me FAKE_REX_SELF=session:x "$TICKET" open "$proj" fix-c "$brief" 2>&1); rc=$?
[ $rc -ne 0 ] && [ ! -e "$DISPATCH_WORKTREES/demo/fix-c" ] && ! grep -q '^new \|^window new' "$FAKE_REX_LOG" \
  && grep -q "rex session rename demo" <<<"$out"
check "own session label differs from repo: refused with rename hint" $?

# 6c. Same, but a demo session exists elsewhere: still refused
sessions '{"session_id":"session:x","label":"ops"},{"session_id":"session:a","label":"demo"}'; : > "$FAKE_REX_LOG"
REX_BLOCK=block:me FAKE_REX_SELF=session:x "$TICKET" open "$proj" fix-c "$brief" >/dev/null 2>&1; rc=$?
[ $rc -ne 0 ] && [ ! -e "$DISPATCH_WORKTREES/demo/fix-c" ] && ! grep -q '^window new' "$FAKE_REX_LOG"
check "own session is not the repo's session: refused" $?

# 7. Close refuses uncommitted changes
echo change > "$wt/a.txt"
"$TICKET" close "$proj" fix-a >/dev/null 2>&1; rc=$?
[ $rc -ne 0 ] && [ -d "$wt" ]; check "close refuses a dirty worktree" $?

# 8. Close refuses an unmerged branch
git -C "$wt" add a.txt && git -C "$wt" -c user.name=t -c user.email=t@t commit -q -m a
"$TICKET" close "$proj" fix-a >/dev/null 2>&1; rc=$?
[ $rc -ne 0 ] && [ -d "$wt" ] && git -C "$proj" show-ref --quiet refs/heads/t/fix-a; check "close refuses an unmerged branch" $?

# 9. After a fast-forward merge, close removes tab, worktree and branch
git -C "$proj" merge -q --ff-only t/fix-a

# 8b. No session labelled with the repo name: refuse rather than leave the tab open
sessions '{"session_id":"session:x","label":"ops"}'
"$TICKET" close "$proj" fix-a >/dev/null 2>&1; rc=$?
[ $rc -ne 0 ] && [ -d "$wt" ] && git -C "$proj" show-ref --quiet refs/heads/t/fix-a
check "close refuses when the repo's session is gone" $?
sessions '{"session_id":"session:a","label":"demo"}'
echo '{"windows":[{"window_id":"window:t1","label":"fix-a 修 A"},{"window_id":"window:t9","label":"fix-ab other"},{"window_id":"window:t2","label":"fix-b"}]}' > "$FAKE_REX_WINDOWS"
: > "$FAKE_REX_LOG"
"$TICKET" close "$proj" fix-a >/dev/null 2>&1; rc=$?
[ $rc -eq 0 ] && [ ! -e "$wt" ] && ! git -C "$proj" show-ref --quiet refs/heads/t/fix-a
check "close removes worktree and branch after merge" $?
grep -qx 'window close -s session:a window:t1' "$FAKE_REX_LOG" && [ "$(grep -c '^window close' "$FAKE_REX_LOG")" -eq 1 ]
check "close shuts only this ticket's tab" $?

rm -rf "$root"
[ "$FAILS" -eq 0 ] && echo "all passed" || { echo "$FAILS failed"; exit 1; }
