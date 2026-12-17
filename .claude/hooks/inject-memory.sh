#!/bin/bash
# SessionStart hook: inject project memory (Learning + Memory) into Claude's context.
# Strips HTML comment blocks (template instructions) and skips a file that has no
# real content (only headings / （尚無…） placeholders).
# A .claude/production-folder file (untracked: a fact about this checkout, not the repo)
# puts a production warning first.
# Memory is injected whole; Learning falls back to titles when the two together pass
# the character threshold. Also nudges a convergence pass.
CLAUDE_DIR="$CLAUDE_PROJECT_DIR/.claude"
LEARNING="$CLAUDE_DIR/Learning.md"
MEMORY="$CLAUDE_DIR/Memory.md"
PRODUCTION="$CLAUDE_DIR/production-folder"

# Convergence threshold: entries (## headings), total lines, or injected characters.
# Claude Code replaces context over 10,000 chars with a file path and a 2,000-char
# preview. Past MAX_CHARS, Learning is injected as titles so the handoff survives.
MAX_ENTRIES=40
MAX_LINES=400
MAX_CHARS=9000

strip_comments() {
  # Single-line comments first: a same-line <!-- --> would open a sed range
  # that never closes and swallow the rest of the file.
  sed -e '/<!--.*-->/d' -e '/<!--/,/-->/d' "$1"
}

# Meaningful = any line that is not blank, not a heading, not a （尚無…） placeholder.
has_content() {
  grep -qvE '^[[:space:]]*$|^#|^（尚無.*）$' <<<"$1"
}

count_chars() { printf '%s' "$1" | python3 -c 'import sys; print(len(sys.stdin.read()))'; }

LEARNING_FULL=""
LEARNING_TITLES=""
MEMORY_BLOCK=""
NUDGE=""
USER_MESSAGE=""

if [ -f "$LEARNING" ]; then
  stripped=$(strip_comments "$LEARNING")
  if has_content "$stripped"; then
    LEARNING_FULL="=== Learning (past mistakes & lessons) ===
$stripped
"
    LEARNING_TITLES="=== Learning (titles only: the full text is over the injection limit) ===
全文在 .claude/Learning.md。動到下列任一主題前，先讀該條全文。
$(grep '^## ' <<<"$stripped")
"
    entries=$(grep -c '^## ' "$LEARNING")
    lines=$(wc -l < "$LEARNING")
    if [ "$entries" -ge "$MAX_ENTRIES" ] || [ "$lines" -ge "$MAX_LINES" ]; then
      NUDGE="[learning] Learning.md 已 ${entries} 條 / ${lines} 行，超過收斂門檻（${MAX_ENTRIES} 條 / ${MAX_LINES} 行）。建議收斂：合併重複、把反覆出現的教訓升級成 AGENTS.md 原則、刪過期條目（判準見 ~/Documents/dotclaude/docs/MAINTENANCE.md §4）。
"
    fi
  fi
fi

if [ -f "$MEMORY" ]; then
  stripped=$(strip_comments "$MEMORY")
  if has_content "$stripped"; then
    MEMORY_BLOCK="=== Memory (where to pick up) ===
$stripped

"
  fi
fi

PRODUCTION_LINE=""
if [ -s "$PRODUCTION" ]; then
  PRODUCTION_LINE="[production] 這個資料夾直接執行正式服務，改檔等於上線：$(tr '\n' ' ' < "$PRODUCTION")。照 AGENTS.md〈Workflow〉：每次變更前確認，commit 前再確認一次。
"
fi

[ -z "$PRODUCTION_LINE$MEMORY_BLOCK$LEARNING_FULL" ] && exit 0

LEARNING_BLOCK="$LEARNING_FULL"
chars=$(count_chars "$MEMORY_BLOCK$LEARNING_FULL")
if [ "$chars" -ge "$MAX_CHARS" ]; then
  LEARNING_BLOCK="$LEARNING_TITLES"
  sent=$(count_chars "$MEMORY_BLOCK$LEARNING_TITLES")
  [ -z "$NUDGE" ] && NUDGE="[learning] Memory.md 加 Learning.md 共 ${chars} 字元，超過 ${MAX_CHARS}，所以 Learning 這次只注入標題。建議收斂 Learning.md、精簡 Memory.md（判準見 ~/Documents/dotclaude/docs/MAINTENANCE.md §4）。
"
  USER_MESSAGE="Memory.md 加 Learning.md 共 ${chars} 字元，超過注入上限 ${MAX_CHARS}。這次 Learning.md 只注入標題（實際注入 ${sent} 字元），Memory.md 完整。請收斂 Learning.md。"
fi

# Memory goes before Learning: if the total still passes Claude Code's cut, the
# 2,000-char preview holds the handoff.
CONTENT="$PRODUCTION_LINE$NUDGE$MEMORY_BLOCK$LEARNING_BLOCK"

# SessionStart: additionalContext reaches the model; systemMessage only reaches the user.
printf '%s' "$CONTENT" | USER_MESSAGE="$USER_MESSAGE" python3 -c 'import os,sys,json
out = {"hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": sys.stdin.read()}}
if os.environ["USER_MESSAGE"]:
    out["systemMessage"] = os.environ["USER_MESSAGE"]
print(json.dumps(out))'
