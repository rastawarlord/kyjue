#!/usr/bin/env python3
"""Summarize the Kyjue diagnostics log. Reports only; never creates tickets.

Reads ~/Library/Logs/Kyjue/kyjue.log (the active file). Each line has the form:
    <ISO8601 timestamp> <LEVEL> [<category>] <message>

Output:
- stdout: one JSON object (machine-readable summary, for a triage agent or the owner).
- stderr: a short human-readable report (counts, errors grouped by message, last 20 error lines).

Standard library only. Usage:
    python3 scripts/triage_logs.py
    python3 scripts/triage_logs.py --log /path/to/kyjue.log
"""

from __future__ import annotations

import argparse
import collections
import datetime
import json
import os
import re
import sys

DEFAULT_LOG = os.path.join(os.path.expanduser("~"), "Library", "Logs", "Kyjue", "kyjue.log")
LINE_PATTERN = re.compile(r"^(\S+) (DEBUG|INFO|WARNING|ERROR) \[([^\]]*)\] (.*)$")
LAST_ERROR_LINES = 20
TOP_GROUPS = 50


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Summarize the Kyjue log. Reports only.")
    parser.add_argument("--log", default=DEFAULT_LOG, help="path to kyjue.log (default: %(default)s)")
    return parser.parse_args(argv)


def summarize(path: str) -> dict:
    counts: collections.Counter[str] = collections.Counter()
    groups: dict[str, dict[str, dict]] = {"ERROR": {}, "WARNING": {}}
    error_lines: collections.deque[str] = collections.deque(maxlen=LAST_ERROR_LINES)
    total = 0
    unparsed = 0

    with open(path, "r", encoding="utf-8", errors="replace") as handle:
        for raw in handle:
            line = raw.rstrip("\n")
            if not line:
                continue
            total += 1
            match = LINE_PATTERN.match(line)
            if not match:
                unparsed += 1
                continue
            stamp, level, category, message = match.groups()
            counts[level] += 1
            if level in groups:
                entry = groups[level].get(message)
                if entry is None:
                    entry = {"message": message, "category": category, "count": 0,
                             "first_seen": stamp, "last_seen": stamp}
                    groups[level][message] = entry
                entry["count"] += 1
                entry["last_seen"] = stamp
            if level == "ERROR":
                error_lines.append(line)

    def ranked(level: str) -> list[dict]:
        ordered = sorted(groups[level].values(), key=lambda item: (-item["count"], item["message"]))
        return ordered[:TOP_GROUPS]

    return {
        "generated_at": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
        "log_path": path,
        "lines_total": total,
        "lines_unparsed": unparsed,
        "counts": {
            "error": counts["ERROR"],
            "warning": counts["WARNING"],
            "info": counts["INFO"],
            "debug": counts["DEBUG"],
        },
        "errors_by_message": ranked("ERROR"),
        "warnings_by_message": ranked("WARNING"),
        "last_error_lines": list(error_lines),
    }


def print_human(summary: dict) -> None:
    out = sys.stderr
    counts = summary["counts"]
    print(f"Kyjue log: {summary['log_path']}", file=out)
    print(f"Lines: {summary['lines_total']} (unparsed: {summary['lines_unparsed']})", file=out)
    print(f"Errors: {counts['error']}   Warnings: {counts['warning']}", file=out)

    print("\nErrors grouped by message:", file=out)
    if not summary["errors_by_message"]:
        print("  none", file=out)
    for item in summary["errors_by_message"]:
        print(f"  {item['count']:>5}  {item['message']}", file=out)

    print("\nWarnings grouped by message:", file=out)
    if not summary["warnings_by_message"]:
        print("  none", file=out)
    for item in summary["warnings_by_message"]:
        print(f"  {item['count']:>5}  {item['message']}", file=out)

    print(f"\nLast {LAST_ERROR_LINES} error lines:", file=out)
    if not summary["last_error_lines"]:
        print("  none", file=out)
    for line in summary["last_error_lines"]:
        print(f"  {line}", file=out)


def main(argv: list[str]) -> int:
    args = parse_args(argv)
    if not os.path.isfile(args.log):
        print(f"No log file at {args.log}. Launch Kyjue once to create it.", file=sys.stderr)
        return 1
    try:
        summary = summarize(args.log)
    except OSError as error:
        print(f"Could not read {args.log}: {error.strerror}", file=sys.stderr)
        return 1
    print_human(summary)
    json.dump(summary, sys.stdout, indent=2, ensure_ascii=False)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
