#!/bin/bash
# Tests for .claude/hooks/inject-memory.sh. Run: bash tests/inject-memory.test.sh
HOOK="$(cd "$(dirname "$0")/.." && pwd)/.claude/hooks/inject-memory.sh"
FAILS=0

check() { # name, condition-exit-code
  if [ "$2" -eq 0 ]; then echo "ok   $1"; else echo "FAIL $1"; FAILS=$((FAILS + 1)); fi
}

new_project() {
  local dir; dir=$(mktemp -d)
  mkdir -p "$dir/.claude"
  echo "$dir"
}

run_hook() { CLAUDE_PROJECT_DIR="$1" bash "$HOOK"; }

# Model-visible context for SessionStart is hookSpecificOutput.additionalContext;
# systemMessage is shown to the user only.
context_of() {
  python3 -c 'import sys,json
d=json.load(sys.stdin)["hookSpecificOutput"]
assert d["hookEventName"]=="SessionStart"
print(d["additionalContext"])'
}

# 1. Learning content reaches the model's context
p=$(new_project)
printf '## 不要用 rm -rf 清 build\n改用 make clean。\n' > "$p/.claude/Learning.md"
out=$(run_hook "$p" | context_of 2>/dev/null)
grep -q '不要用 rm -rf 清 build' <<<"$out"; check "learning in additionalContext" $?

# 2. Placeholder-only files inject nothing
p=$(new_project)
printf '# Learning\n\n（尚無條目）\n' > "$p/.claude/Learning.md"
out=$(run_hook "$p")
[ -z "$out" ]; check "placeholder-only injects nothing" $?

# 3. Oversized content puts the convergence nudge first, inside the 2,000-char preview
p=$(new_project)
for i in $(seq 1 30); do
  printf '## 教訓 %d\n%s\n' "$i" "$(printf '這是一段很長的教訓內容%.0s' $(seq 1 40))"
done > "$p/.claude/Learning.md"
out=$(run_hook "$p" | context_of 2>/dev/null)
head -c 2000 <<<"$out" | grep -q '^\[learning\]'; check "oversize nudge within preview" $?

# 4. Oversized Learning must not cost the handoff: Memory arrives whole, under the 10,000-char cut
p=$(new_project)
for i in $(seq 1 30); do
  printf '## 教訓 %d\n%s\n' "$i" "$(printf '這是一段很長的教訓內容%.0s' $(seq 1 40))"
done > "$p/.claude/Learning.md"
printf '## 下次入口\n%s\n交接結尾標記\n' "$(printf '交接內容%.0s' $(seq 1 300))" > "$p/.claude/Memory.md"
raw=$(run_hook "$p")
out=$(context_of <<<"$raw" 2>/dev/null)
[ "$(printf '%s' "$out" | python3 -c 'import sys; print(len(sys.stdin.read()))')" -lt 10000 ]
check "oversize stays under the 10,000-char cut" $?
grep -q '交接結尾標記' <<<"$out"; check "oversize keeps Memory whole" $?
grep -q '^## 教訓 30$' <<<"$out"; check "oversize keeps every Learning title" $?
grep -q '\.claude/Learning\.md' <<<"$out"; check "oversize points to the full Learning file" $?
python3 -c 'import sys,json; sys.exit(0 if "Learning.md" in json.load(sys.stdin).get("systemMessage","") else 1)' <<<"$raw"
check "oversize tells the user" $?

# 5. Within budget nothing is dropped and the user is not bothered
p=$(new_project)
printf '## 不要用 rm -rf 清 build\n改用 make clean。\n' > "$p/.claude/Learning.md"
printf '## 下次入口\n接著做 X。\n' > "$p/.claude/Memory.md"
raw=$(run_hook "$p")
out=$(context_of <<<"$raw" 2>/dev/null)
grep -q '改用 make clean。' <<<"$out" && grep -q '接著做 X。' <<<"$out"; check "in-budget keeps both bodies" $?
python3 -c 'import sys,json; sys.exit(1 if "systemMessage" in json.load(sys.stdin) else 0)' <<<"$raw"
check "in-budget sends no user message" $?

# 6. A production-folder marker reaches the model first, even with no Memory or Learning
p=$(new_project)
printf '存檔即上正式站：app/static\n' > "$p/.claude/production-folder"
out=$(run_hook "$p" | context_of 2>/dev/null)
head -1 <<<"$out" | grep -q '^\[production\]'; check "production marker injected without memory" $?
grep -q '存檔即上正式站：app/static' <<<"$out"; check "production marker carries its reason" $?
printf '## 下次入口\n接著做 X。\n' > "$p/.claude/Memory.md"
out=$(run_hook "$p" | context_of 2>/dev/null)
head -1 <<<"$out" | grep -q '^\[production\]' && grep -q '接著做 X。' <<<"$out"; check "production marker comes before memory" $?

# 7. No marker, no production line
p=$(new_project)
printf '## 下次入口\n接著做 X。\n' > "$p/.claude/Memory.md"
out=$(run_hook "$p" | context_of 2>/dev/null)
! grep -q '\[production\]' <<<"$out"; check "no marker means no production line" $?

[ "$FAILS" -eq 0 ] && echo "all passed" || { echo "$FAILS failed"; exit 1; }
