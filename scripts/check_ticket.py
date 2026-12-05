#!/usr/bin/env python3
"""Checks a Kyjue ticket file written by an agent against the project's ticket rules.

Usage: python3 scripts/check_ticket.py <path-to-ticket.md> [more files...]

Exits 0 when every file passes. Exits 1 and lists each broken rule otherwise.
Rules come from the agent definitions in docs/agents/ and the agreed rules in docs/ticket-types.md.
"""
import datetime
import re
import sys
from pathlib import Path

MAX_WORDS = 15_000
MAX_CHARS = 200_000
WORKFLOW = {"To Do", "Blocked", "In Progress", "Review", "Done"}
PRIORITIES = {"Critical", "High", "Medium", "Low"}
SEVERITIES = {"Critical", "High", "Medium", "Low"}
TYPES = {"Epic", "Story", "Task", "Sub-task", "Bug", "Change Request", "Job"}
PLATFORMS = {"macOS", "iPhone", "iPad", "Watch", "Shared"}

# Headings each type must contain, in order-independent form. "### " headings are sub-sections.
REQUIRED_HEADINGS = {
    "Epic": [
        "## Background", "## Goal and success measures", "## Scope", "### In scope",
        "### Out of scope", "## Who is affected", "## Approach", "## Child items (planned)",
        "## Risks and mitigations", "## Security and privacy considerations", "## Dependencies",
        "## Open questions", "## Acceptance for the Epic",
    ],
    "Story": ["## Story", "## Context", "## Acceptance criteria", "## Out of scope", "## Notes"],
    "Task": ["## Description", "## Done when", "## Notes"],
    "Sub-task": ["## Description", "## Done when"],
    "Bug": [
        "## Steps to reproduce", "## Expected result", "## Actual result",
        "## Environment", "## Severity reason",
    ],
    "Change Request": [
        "## Reason", "## Impact", "## Risk", "## Rollback plan", "## Planned date", "## Approver",
    ],
    "Job": ["## Schedule or trigger", "## Owner", "## Inputs", "## Outputs", "## Runbook"],
}

# Front-matter keys that carry an estimate, and the only types allowed to have each.
ESTIMATE_KEYS = {"story_points": {"Story"}, "hours_estimate": {"Task", "Sub-task"}}
FORBIDDEN_ON_EPIC = {"estimate", "progress"}  # story_points and hours_estimate are covered by ESTIMATE_KEYS
REQUIRED_KEYS = ["type", "summary", "status", "priority", "owner", "platform"]


def split_front_matter(text: str):
    match = re.match(r"^---\n(.*?)\n---\n(.*)$", text, re.S)
    if not match:
        return None, text
    fields = {}
    for line in match.group(1).splitlines():
        if ":" in line:
            key, _, value = line.partition(":")
            fields[key.strip()] = value.strip()
    return fields, match.group(2)


def section(body: str, heading: str) -> str | None:
    """Return the text under a heading, up to the next heading of the same or higher level."""
    level = len(heading) - len(heading.lstrip("#"))
    lines = body.splitlines()
    start = None
    for i, line in enumerate(lines):
        if line.strip() == heading:
            start = i + 1
            break
    if start is None:
        return None
    out = []
    for line in lines[start:]:
        m = re.match(r"^(#{1,6}) ", line)
        if m and len(m.group(1)) <= level:
            break
        out.append(line)
    return "\n".join(out)


def count_items(text: str) -> int:
    return len(re.findall(r"^\s*(\d+\.|[-*])\s+\S", text, re.M))


def check(path: Path) -> list[str]:
    problems: list[str] = []
    text = path.read_text(encoding="utf-8")
    # Secret and email checks run first, so they also cover files without front matter.
    # Token prefixes are assembled from parts so this file does not contain them literally.
    token_prefixes = ["gh" + "p_", "github" + "_pat_", "gl" + "pat-", "AK" + "IA[0-9A-Z]{16}", "BEGIN [A-Z ]*PRIV" + "ATE KEY"]
    if re.search("|".join(token_prefixes), text):
        problems.append("looks like a secret or token; remove it")
    if re.search(r"[\w.+-]+@[\w-]+\.[\w.]+", text):
        problems.append("looks like an email address; remove it")
    fields, body = split_front_matter(text)
    if fields is None:
        problems.append("missing front matter block (--- ... ---) at the top of the file")
        return problems

    ticket_type = fields.get("type", "")
    # Epics span platforms, so they carry no single platform field.
    for key in REQUIRED_KEYS:
        if key == "platform" and ticket_type == "Epic":
            continue
        if not fields.get(key):
            problems.append(f"front matter field '{key}' is missing or empty")

    if ticket_type and ticket_type not in TYPES:
        problems.append(f"type must be one of {sorted(TYPES)}, found '{ticket_type}'")

    if fields.get("status") and fields["status"] not in WORKFLOW:
        problems.append(f"status must be one of {sorted(WORKFLOW)}, found '{fields['status']}'")
    if fields.get("priority") and fields["priority"] not in PRIORITIES:
        problems.append(f"priority must be one of {sorted(PRIORITIES)}, found '{fields['priority']}'")
    if fields.get("platform") and fields["platform"] not in PLATFORMS:
        problems.append(f"platform must be one of {sorted(PLATFORMS)}, found '{fields['platform']}'")

    summary = fields.get("summary", "")
    words = len(summary.split())
    if summary and not 6 <= words <= 12:
        problems.append(f"summary has {words} word(s); it must have 6 to 12")
    if summary.endswith("."):
        problems.append("summary must not end with a period")

    for key in ["target_start", "target_end"]:
        if fields.get(key):
            try:
                datetime.date.fromisoformat(fields[key])
            except ValueError:
                problems.append(f"{key} must be a date in YYYY-MM-DD, found '{fields[key]}'")
    if fields.get("target_start") and fields.get("target_end"):
        try:
            if datetime.date.fromisoformat(fields["target_end"]) < datetime.date.fromisoformat(fields["target_start"]):
                problems.append("target_end is before target_start")
        except ValueError:
            pass

    body_words = len(body.split())
    if body_words > MAX_WORDS:
        problems.append(f"body has {body_words} words; the limit is {MAX_WORDS:,}")
    if len(body) > MAX_CHARS:
        problems.append(f"body has {len(body):,} characters; the limit is {MAX_CHARS:,}")

    # Estimate rules: each estimate key is allowed only on its own types.
    for key, allowed in ESTIMATE_KEYS.items():
        if key in fields and ticket_type not in allowed:
            problems.append(f"'{key}' is not allowed on {ticket_type or 'this type'}; allowed on {sorted(allowed)}")
    if ticket_type == "Story" and not fields.get("story_points"):
        problems.append("Story needs story_points")
    if ticket_type in {"Task", "Sub-task"} and not fields.get("hours_estimate"):
        problems.append(f"{ticket_type} needs hours_estimate")
    if ticket_type == "Epic":
        for key in FORBIDDEN_ON_EPIC & fields.keys():
            problems.append(f"Epics must not have '{key}'; they have no estimate and no progress value")
    if ticket_type == "Sub-task" and not fields.get("parent"):
        problems.append("Sub-task needs a parent (a Story or a Task)")
    if ticket_type == "Bug":
        if fields.get("severity") not in SEVERITIES:
            problems.append(f"Bug needs severity of {sorted(SEVERITIES)}, found '{fields.get('severity', '')}'")

    # Required headings for the type.
    for heading in REQUIRED_HEADINGS.get(ticket_type, []):
        if section(body, heading) is None:
            problems.append(f"{ticket_type} is missing heading '{heading}'")

    if ticket_type == "Epic":
        children = re.findall(r"^\|\s*[^|]+\|\s*(Story|Task|Sub-task|Bug|Change Request|Job)\s*\|", body, re.M)
        if len(children) < 3:
            problems.append(f"Epic lists {len(children)} planned children with a type; it needs at least 3")
        risk_rows = re.findall(r"^\|\s*(?!Risk\b|-)[^|]+\|\s*(Low|Medium|High)\s*\|\s*(Low|Medium|High)\s*\|", body, re.M)
        if len(risk_rows) < 3:
            problems.append(f"Epic lists {len(risk_rows)} risks; it needs at least 3")
        questions = section(body, "## Open questions") or ""
        if not re.search(r"^\d+\. ", questions, re.M):
            problems.append("Epic needs numbered open questions, each with an owner")

    if ticket_type == "Story":
        ac = section(body, "## Acceptance criteria") or ""
        if count_items(ac) < 3:
            problems.append(f"Story has {count_items(ac)} acceptance criteria; it needs at least 3")
        if not re.search(r"^As an? .+, I want .+, so that .+", body, re.M):
            problems.append("Story needs the sentence 'As a ..., I want ..., so that ...'")

    if ticket_type == "Bug":
        steps = section(body, "## Steps to reproduce") or ""
        if not re.search(r"^\s*\d+\. \S", steps, re.M):
            problems.append("Bug needs numbered steps to reproduce")

    if ticket_type == "Change Request":
        rollback = section(body, "## Rollback plan") or ""
        if count_items(rollback) < 2:
            problems.append("Change Request rollback plan needs at least 2 concrete steps")
        planned = section(body, "## Planned date") or ""
        date_match = re.search(r"\d{4}-\d{2}-\d{2}", planned)
        if not date_match:
            problems.append("Change Request planned date must contain a date in YYYY-MM-DD")
        else:
            try:
                datetime.date.fromisoformat(date_match.group(0))
            except ValueError:
                problems.append("Change Request planned date is not a real calendar date")

    if ticket_type == "Job":
        schedule = (section(body, "## Schedule or trigger") or "").strip()
        if len(schedule) < 10:
            problems.append("Job needs a concrete schedule or trigger")
        runbook = section(body, "## Runbook") or ""
        if count_items(runbook) < 2:
            problems.append("Job runbook needs at least 2 numbered steps a person could follow")


    return problems


def main(argv: list[str]) -> int:
    if not argv:
        print(__doc__)
        return 2
    failed = False
    for name in argv:
        path = Path(name)
        problems = check(path)
        if problems:
            failed = True
            print(f"FAIL {path}")
            for problem in problems:
                print(f"  - {problem}")
        else:
            print(f"PASS {path}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
