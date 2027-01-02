#!/bin/bash
# Tests for tools/backlog-view.py on throwaway backlog files.
# Run: bash tests/backlog-view.test.sh
SRC="$(cd "$(dirname "$0")/.." && pwd)"
VIEW="$SRC/tools/backlog-view.py"
FAILS=0

check() { # name, condition-exit-code
  if [ "$2" -eq 0 ]; then echo "ok   $1"; else echo "FAIL $1"; FAILS=$((FAILS + 1)); fi
}

root=$(mktemp -d)
mkdir -p "$root/alpha/.claude" "$root/beta/.claude"
cat > "$root/alpha/.claude/open-todo-backlog.md" <<'EOF'
# 剩餘工作總表

> 說明

## 🎯 剩餘項目

### 採購（剩 3 條）
- [等:採購] #89 填報價對照表
- 新功能：
  - [可做] A6 帶到合約出貨
  - [等:我] A7 要不要做
- 沒標記的一條

### 其他（剩 1 條）
- [觸發] 真的發生再修

## 已完成
- [等:採購] 這段不算
EOF
cat > "$root/beta/.claude/open-todo-backlog.md" <<'EOF'
## 🎯 剩餘項目

### 回測（剩 2 條）
- [可做] 跑到 200 次
- [等:採購] 另一個 repo 也等採購
EOF

out=$(python3 "$VIEW" "$root/alpha" "$root/beta"); rc=$?
[ $rc -eq 0 ]; check "view exits 0 even with untagged items" $?
grep -q '等別人（2）' <<<"$out" && grep -q '採購（2）' <<<"$out"; check "等別人 grouped by person across repos" $?
grep -q '等我（1）' <<<"$out" && grep -q 'A7 要不要做' <<<"$out"; check "children of a group are the items" $?
! grep -q '新功能' <<<"$out"; check "a group's own line is not an item" $?
grep -q '可做（2）' <<<"$out" && grep -q '觸發（1）' <<<"$out"; check "可做 and 觸發 counted" $?
! grep -q '這段不算' <<<"$out"; check "only the 🎯 section is read" $?
grep -q '未標記（1）' <<<"$out"; check "untagged items shown" $?

out=$(python3 "$VIEW" --check "$root/alpha" "$root/beta"); rc=$?
[ $rc -eq 1 ] && grep -q "open-todo-backlog.md:12  沒標記的一條" <<<"$out"; check "--check lists file:line and exits 1" $?
out=$(python3 "$VIEW" --check "$root/beta"); rc=$?
[ $rc -eq 0 ] && grep -q 'all tagged' <<<"$out"; check "--check exits 0 when all tagged" $?

python3 "$VIEW" "$root/nope" >/dev/null 2>&1; [ $? -ne 0 ]; check "missing backlog is an error" $?

repo="$root/gamma"; file="$repo/.claude/open-todo-backlog.md"
mkdir -p "$repo/.claude"
cat > "$file" <<'EOF'
# 剩餘工作總表

## 🎯 剩餘項目

### 採購（剩 3 條）
- [等:採購] #89 填報價對照表：剩 373 筆
- 新功能：
  - [可做] A6 帶到合約出貨
- [觸發] B-7 已經有編號

## 已完成
- [可做] 這段不算
EOF
git -C "$repo" init -q; save() { git -C "$repo" add -A; git -C "$repo" -c user.name=x -c user.email=x@example.com commit -qm x; }
python3 "$VIEW" --number "$repo" >/dev/null; check "--number exits 0" $?
grep -q '^- \[等:採購\] B-8 #89' "$file" && grep -q '^  - \[可做\] B-9 A6' "$file" && grep -q '^- \[觸發\] B-7 已經' "$file"; check "--number goes on after the highest, and keeps what is there" $?
grep -q '^- 新功能' "$file" && grep -q '^- \[可做\] 這段不算' "$file"; check "--number leaves groups and other parts alone" $?
before=$(cat "$file"); python3 "$VIEW" --number "$repo" >/dev/null; [ "$before" = "$(cat "$file")" ]; check "--number again changes nothing" $?
save
python3 - "$file" <<'EOF'
import sys
p=sys.argv[1]; t=open(p).read()
t=t.replace("  - [可做] B-9 A6 帶到合約出貨\n","  - [可做] 新的一條\n").replace("B-8 #89 填報價對照表：剩 373 筆","#89 填報價對照表：剩 12 筆")
open(p,"w").write(t)
EOF
python3 "$VIEW" --number "$repo" >/dev/null
grep -q 'B-10 新的一條' "$file"; check "the number of a deleted item is not used again" $?
grep -q 'B-8 #89 填報價對照表：剩 12 筆' "$file"; check "an item that lost its number gets it back from git" $?
printf -- '\n- [可做] B-7 重複\n' > "$root/dup"; sed -i.bak "/B-7 已經有編號/r $root/dup" "$file"; before=$(cat "$file")
python3 "$VIEW" --number "$repo" >/dev/null 2>&1; [ $? -ne 0 ] && [ "$before" = "$(cat "$file")" ]; check "a number used twice is an error, and nothing is written" $?
python3 "$VIEW" --number >/dev/null 2>&1; [ $? -ne 0 ]; check "--number needs a path" $?

rm -rf "$root"
[ "$FAILS" -eq 0 ] && echo "all passed" || { echo "$FAILS failed"; exit 1; }
