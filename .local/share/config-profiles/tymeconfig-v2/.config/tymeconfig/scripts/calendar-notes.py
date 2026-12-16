#!/usr/bin/env python3
"""Local Markdown calendar notes helper for tymeconfig v2."""

from __future__ import annotations

import json
import os
from pathlib import Path
import re
import sys

CAL_DIR = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share")) / "tymeconfig/calendar"
CAL_DIR.mkdir(parents=True, exist_ok=True)

DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def _note_path(date_str: str) -> Path:
    if not DATE_RE.match(date_str):
        raise ValueError(f"Invalid date: {date_str}")
    return CAL_DIR / f"{date_str}.md"


def _parse_items(path: Path) -> list[dict]:
    if not path.exists():
        return []
    items = []
    for idx, line in enumerate(path.read_text(encoding="utf-8").splitlines()):
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        if stripped.startswith("- [x] ") or stripped.startswith("- [X] "):
            items.append({"index": idx, "done": True, "text": stripped[6:].strip()})
        elif stripped.startswith("- [ ] "):
            items.append({"index": idx, "done": False, "text": stripped[6:].strip()})
        elif stripped.startswith("- "):
            items.append({"index": idx, "done": False, "text": stripped[2:].strip()})
    return items


def _write_items(path: Path, date_str: str, items: list[dict]) -> None:
    if not items:
        if path.exists():
            path.unlink()
        return
    lines = [f"# {date_str}", ""]
    for item in items:
        box = "x" if item["done"] else " "
        lines.append(f"- [{box}] {item['text']}")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def cmd_list_month(ym: str) -> None:
    marked: dict[str, int] = {}
    for p in sorted(CAL_DIR.glob(f"{ym}-*.md")):
        items = _parse_items(p)
        if items:
            marked[p.stem] = len(items)
    print(json.dumps({"month": ym, "dates": marked}))


def cmd_get(date_str: str) -> None:
    p = _note_path(date_str)
    items = _parse_items(p)
    print(json.dumps({"date": date_str, "path": str(p), "items": items}))


def cmd_add(date_str: str, text: str) -> None:
    clean = " ".join(text.strip().splitlines())
    if not clean:
        cmd_get(date_str)
        return
    p = _note_path(date_str)
    items = _parse_items(p)
    items.append({"index": len(items), "done": False, "text": clean})
    _write_items(p, date_str, items)
    cmd_get(date_str)


def cmd_toggle(date_str: str, pos: int) -> None:
    p = _note_path(date_str)
    items = _parse_items(p)
    if 0 <= pos < len(items):
        items[pos]["done"] = not items[pos]["done"]
        _write_items(p, date_str, items)
    cmd_get(date_str)


def cmd_delete(date_str: str, pos: int) -> None:
    p = _note_path(date_str)
    items = _parse_items(p)
    if 0 <= pos < len(items):
        items.pop(pos)
        _write_items(p, date_str, items)
    cmd_get(date_str)


def main() -> int:
    if len(sys.argv) < 3:
        print("Usage: calendar-notes.py <month YYYY-MM|get YYYY-MM-DD|add YYYY-MM-DD TEXT|toggle YYYY-MM-DD IDX|delete YYYY-MM-DD IDX>", file=sys.stderr)
        return 1
    action = sys.argv[1]
    if action == "month":
        cmd_list_month(sys.argv[2])
    elif action == "get":
        cmd_get(sys.argv[2])
    elif action == "add":
        cmd_add(sys.argv[2], " ".join(sys.argv[3:]))
    elif action == "toggle":
        cmd_toggle(sys.argv[2], int(sys.argv[3]))
    elif action == "delete":
        cmd_delete(sys.argv[2], int(sys.argv[3]))
    else:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
