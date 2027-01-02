#!/usr/bin/env python3
"""Cross-repo view of .claude/open-todo-backlog.md, grouped by who acts next.

Each counted item in the first "## 🎯" section starts with one tag:
  [等:我]  [等:<person or team>]  [可做]  [觸發]
A top-level "- " item with "  - " children is a group; its children are the
items (the same counting rule /r-backlog uses for "剩 N 條").

Usage:
  backlog-view.py [PATH ...]          show items grouped by tag
  backlog-view.py --check [PATH ...]  list untagged items; exit 1 if any
  backlog-view.py --number PATH ...   give tagged items without one a number, B-N

A number stays with its item for good: "- [可做] B-45 text". The next free one is
kept in the file as "<!-- next: B-46 -->", so that a deleted number is not used
again. An item that lost its number gets it back from the last commit.
PATH is a repo folder or a backlog file. Without PATH, every repo up to two
levels under ~/Documents is scanned.
"""
import difflib
import re
import subprocess
import sys
from pathlib import Path

REL = Path(".claude/open-todo-backlog.md")
TAG = re.compile(r"^\[(等:([^\]\s][^\]]*)|可做|觸發)\]\s*")
NUMBER = re.compile(r"^B-(\d+)\s+")
NEXT = re.compile(r"^<!-- next: B-(\d+) -->$")
SAME = 0.6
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
    yield from items_in(path.read_text(encoding="utf-8").split("\n"))


def items_in(lines):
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


def split_number(text):
    """(tag with its space, number or None, the rest), or None without a tag."""
    tag = TAG.match(text)
    if not tag:
        return None
    rest = text[tag.end():]
    number = NUMBER.match(rest)
    return tag.group(0).strip(), int(number.group(1)) if number else None, rest[number.end():] if number else rest


def committed(path):
    run = subprocess.run(["git", "-C", str(path.parent), "show", f"HEAD:./{path.name}"], capture_output=True, text=True)
    return run.stdout.split("\n") if run.returncode == 0 else []


def assign_numbers(path):
    """Number the items of one file. Returns what was done, as text."""
    lines = path.read_text(encoding="utf-8").split("\n")
    found = [(no - 1, split_number(text)) for no, _, text in items_in(lines)]
    found = [(at, parts) for at, parts in found if parts]
    used = [number for _, (_, number, _) in found if number is not None]
    twice = sorted({n for n in used if used.count(n) > 1})
    if twice:
        sys.exit(f"{path}: used twice: " + ", ".join(f"B-{n}" for n in twice))
    before = [split_number(text) for _, _, text in items_in(committed(path))]
    lost = {p[1]: p[2] for p in before if p and p[1] is not None and p[1] not in used}
    counter = next((i for i, l in enumerate(lines) if NEXT.match(l)), None)
    upcoming = max([0, *used, *lost]) + 1
    if counter is not None:
        upcoming = max(upcoming, int(NEXT.match(lines[counter]).group(1)))
    done = []
    for at, (tag, number, text) in found:
        if number is not None:
            continue
        score, old = max(((difflib.SequenceMatcher(None, was, text).ratio(), n) for n, was in lost.items()), default=(0, None))
        if score >= SAME:
            number = old
            del lost[old]
        else:
            number, upcoming = upcoming, upcoming + 1
        lines[at] = lines[at].replace(tag, f"{tag} B-{number}", 1)
        done.append(f"B-{number}  {short(text)}")
    marker = f"<!-- next: B-{upcoming} -->"
    if counter is not None:
        lines[counter] = marker
    elif found:
        start = next(i for i, l in enumerate(lines) if l.startswith("## 🎯"))
        lines[start:start] = [marker, ""]
    path.write_text("\n".join(lines), encoding="utf-8")
    return done


def short(text):
    return text if len(text) <= WIDTH else text[:WIDTH] + "…"


def main(argv):
    check = "--check" in argv
    number = "--number" in argv
    args = [a for a in argv if a not in ("--check", "--number")]
    if number and not args:
        sys.exit("--number needs a PATH")
    paths = [resolve(a) for a in args] if args else discover(Path.home() / "Documents")
    missing = [p for p in paths if not p.is_file()]
    if missing:
        sys.exit("no backlog file: " + ", ".join(map(str, missing)))

    if number:
        for path in paths:
            done = assign_numbers(path)
            print("\n".join(done) if done else "all numbered")
        return 0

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
