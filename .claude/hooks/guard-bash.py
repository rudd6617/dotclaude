#!/usr/bin/env python3
"""PreToolUse(Bash) hook: refuse a commit or push chained behind a check piped to tail/head.

`check | tail -5 && git commit` commits on tail's exit status, so a red check still
commits and pushes. Exit 2 blocks the call and hands the reason back to the model.
"""
import json
import re
import sys

PIPE_TO_VIEWER = re.compile(r"\|\s*(tail|head)\b")
GIT_WRITE = re.compile(r"\bgit\s+(commit|push)\b")

REASON = (
    "擋下：同一條指令裡有 `| tail`／`| head` 又有 git commit／push。"
    "管線的結束碼是 tail／head 的，檢查失敗也會照樣 commit／push。"
    "拆成兩次呼叫：先 `cmd > <log> 2>&1; echo \"exit=$?\"`，看到 exit=0 再另外 commit／push。"
)


def main():
    try:
        command = json.load(sys.stdin).get("tool_input", {}).get("command", "")
    except (ValueError, AttributeError):
        return 0
    if PIPE_TO_VIEWER.search(command) and GIT_WRITE.search(command):
        print(REASON, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
