#!/usr/bin/env python3
"""Regenerate tickets/BOARD.md from individual tickets/T-*.md YAML frontmatter."""

from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
TICKETS_DIR = ROOT / "tickets"
BOARD_PATH = TICKETS_DIR / "BOARD.md"

FM_RE = re.compile(r"^---\s*\n(.*?)\n---\s*\n", re.DOTALL)


def parse_frontmatter(path: pathlib.Path) -> dict[str, str]:
    text = path.read_text(encoding="utf-8")
    m = FM_RE.match(text)
    if not m:
        raise ValueError(f"Missing YAML frontmatter in {path}")
    data: dict[str, str] = {}
    for line in m.group(1).splitlines():
        line = line.strip()
        if not line or line.startswith("#") or ":" not in line:
            continue
        k, v = line.split(":", 1)
        data[k.strip()] = v.strip().strip('"').strip("'")
    data["_file"] = path.name
    return data


def main() -> int:
    ticket_files = sorted(TICKETS_DIR.glob("T-*.md"))
    tickets = [parse_frontmatter(p) for p in ticket_files]

    waves: dict[str, list[dict[str, str]]] = {}
    for t in tickets:
        waves.setdefault(t.get("wave", "Unassigned"), []).append(t)

    status_counts: dict[str, int] = {}
    for t in tickets:
        s = t.get("status", "todo")
        status_counts[s] = status_counts.get(s, 0) + 1

    lines = [
        "# AvianLens S3 — App Store & ESP32 Launch Ticket Board",
        "",
        "> **Auto-generated** by `python3 scripts/ticket_board.py`. Do not hand-edit this file in parallel lanes; edit your individual `tickets/T-XXX.md` file instead.",
        "",
        f"**Summary:** {len(tickets)} total tickets — "
        + ", ".join(f"`{k}`: {v}" for k, v in sorted(status_counts.items())),
        "",
        "See [CONCURRENCY_PROTOCOL.md](CONCURRENCY_PROTOCOL.md) for git worktree & file-isolation rules.",
        "",
    ]

    wave_order = [
        "Wave 0 (Sequential Foundation)",
        "Wave 1 (Parallel Execution)",
        "Wave 2 (Sequential Integration)",
        "Wave 3 (Hardware & App Store Release)",
        "Backlog (Post-Launch)",
    ]
    for w in wave_order + [k for k in waves if k not in wave_order]:
        items = waves.get(w, [])
        if not items:
            continue
        lines.append(f"## {w}")
        lines.append("")
        lines.append("| ID | Pri | Status | Lane | Title | Depends On |")
        lines.append("|---|---|---|---|---|---|")
        for t in items:
            tid = t.get("id", t["_file"])
            pri = t.get("priority", "P2")
            status = t.get("status", "todo")
            lane = t.get("lane", "-")
            title = t.get("title", "")
            deps = t.get("depends_on", "none")
            lines.append(
                f"| [{tid}]({t['_file']}) | **{pri}** | `{status}` | {lane} | {title} | {deps} |"
            )
        lines.append("")

    BOARD_PATH.write_text("\n".join(lines), encoding="utf-8")
    print(f"Updated {BOARD_PATH} with {len(tickets)} tickets.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
