#!/bin/bash
# Tests for .claude/hooks/guard-bash.py. Run: bash tests/guard-bash.test.sh
HOOK="$(cd "$(dirname "$0")/.." && pwd)/.claude/hooks/guard-bash.py"
FAILS=0

check() { # name, condition-exit-code
  if [ "$2" -eq 0 ]; then echo "ok   $1"; else echo "FAIL $1"; FAILS=$((FAILS + 1)); fi
}

run_hook() { # command -> exit code of the hook
  CMD="$1" python3 -c 'import json, os; print(json.dumps({"tool_input": {"command": os.environ["CMD"]}}))' \
    | python3 "$HOOK" 2>/dev/null
}

run_hook 'pytest -q | tail -5 && git commit -m x'; [ $? -eq 2 ]; check "tail then commit blocked" $?
run_hook 'ruff check . | head -20 && git push'; [ $? -eq 2 ]; check "head then push blocked" $?
run_hook 'git log --oneline | head -5'; [ $? -eq 0 ]; check "read-only pipe passes" $?
run_hook 'pytest -q > /tmp/log 2>&1; echo "exit=$?"'; [ $? -eq 0 ]; check "check without commit passes" $?
run_hook 'git commit -m x && git push'; [ $? -eq 0 ]; check "commit without pipe passes" $?
echo '{' | python3 "$HOOK"; [ $? -eq 0 ]; check "bad input passes" $?

[ "$FAILS" -eq 0 ] && echo "all passed" || { echo "$FAILS failed"; exit 1; }
