#!/usr/bin/env python3
"""Cross-repo view of .claude/open-todo-backlog.md, grouped by who acts next.

Each counted item in the first "## 🎯" section starts with one tag:
  [等:我]  [等:<person or team>]  [可做]  [觸發]
A top-level "- " item with "  - " children is a group; its children are the
items (the same counting rule /r-backlog uses for "剩 N 條").

Usage:
  backlog-view.py [PATH ...]          show items grouped by tag
  backlog-view.py --check [PATH ...]  list untagged items; exit 1 if any
PATH is a repo folder or a backlog file. Without PATH, every repo up to two
levels under ~/Documents is scanned.
"""
import re
import sys
from pathlib import Path

REL = Path(".claude/open-todo-backlog.md")
TAG = re.compile(r"^\[(等:([^\]\s][^\]]*)|可做|觸發)\]\s*")
WIDTH = 60


def discover(root):
    found = []
    for pattern in ("*/" + str(REL), "*/*/" + str(REL)):
        found += [p for p in root.glob(pattern) if ".worktrees" not in p.parts]
    return sorted(found)


def resolve(arg):
    p = Path(arg).expanduser()
    return p / REL if p.is_dir() else p


def items(path):
    """Yield (line_no, category, text) for each counted item."""
    lines = path.read_text(encoding="utf-8").split("\n")
    start = next((i for i, l in enumerate(lines) if l.startswith("## 🎯")), None)
    if start is None:
        return
    end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("## ")), len(lines))
    category = ""
    rows = []
    for i in range(start + 1, end):
        line = lines[i]
        if line.startswith("### "):
            category = re.sub(r"[（(].*$", "", line[4:]).replace("**", "").strip()
        elif line.startswith("- "):
            rows.append([i + 1, category, line[2:].strip(), 0])
        elif re.match(r"^\s{2,}- ", line) and rows:
            rows.append([i + 1, category, line.strip()[2:].strip(), 1])
    for k, (no, cat, text, depth) in enumerate(rows):
        has_children = depth == 0 and k + 1 < len(rows) and rows[k + 1][3] == 1
        if not has_children:
            yield no, cat, text


def short(text):
    return text if len(text) <= WIDTH else text[:WIDTH] + "…"


def main(argv):
    check = "--check" in argv
    args = [a for a in argv if a != "--check"]
    paths = [resolve(a) for a in args] if args else discover(Path.home() / "Documents")
    missing = [p for p in paths if not p.is_file()]
    if missing:
        sys.exit("no backlog file: " + ", ".join(map(str, missing)))

    groups = {"我": [], "別人": {}, "可做": [], "觸發": [], "未標記": []}
    for path in paths:
        repo = path.parent.parent.name
        for no, cat, text in items(path):
            m = TAG.match(text)
            body = TAG.sub("", text)
            entry = (repo, cat, body, f"{path}:{no}")
            if not m:
                groups["未標記"].append(entry)
            elif m.group(1) == "可做" or m.group(1) == "觸發":
                groups[m.group(1)].append(entry)
            elif m.group(2) == "我":
                groups["我"].append(entry)
            else:
                groups["別人"].setdefault(m.group(2).strip(), []).append(entry)

    if check:
        for repo, cat, body, where in groups["未標記"]:
            print(f"{where}  {short(body)}")
        n = len(groups["未標記"])
        print(f"{n} untagged" if n else "all tagged")
        return 1 if n else 0

    def show(title, entries):
        print(f"\n{title}（{len(entries)}）")
        for repo, cat, body, _ in entries:
            print(f"  {repo:<20} 〈{cat}〉 {short(body)}")

    show("等我", groups["我"])
    others = groups["別人"]
    print(f"\n等別人（{sum(len(v) for v in others.values())}）")
    for who in sorted(others, key=lambda w: -len(others[w])):
        print(f"  {who}（{len(others[who])}）")
        for repo, cat, body, _ in others[who]:
            print(f"    {repo:<18} 〈{cat}〉 {short(body)}")
    show("可做", groups["可做"])
    show("觸發", groups["觸發"])
    if groups["未標記"]:
        show("未標記", groups["未標記"])
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
