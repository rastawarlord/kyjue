#!/usr/bin/env python3
"""Checks that a Kyjue backup file has the shape the app writes.

Exits 1 when a required field is missing or has the wrong type, and when any
credential field (password hash, salt, iteration count) appears anywhere.
Standard library only, so it runs on a plain GitHub Actions runner.
"""
import json
import sys

REQUIRED_TOP = {"format": str, "version": int, "createdAt": str, "projects": list, "users": list}
REQUIRED_PROJECT = {
    "id": str, "name": str, "key": str, "createdAt": str, "requiresChangeRequestApproval": bool,
    "sprints": list, "programIncrements": list, "items": list,
}
REQUIRED_ITEM = {
    "id": str, "itemKey": str, "numericId": int, "type": str, "status": str, "priority": str,
    "resolution": str, "labels": list, "typeFields": dict, "comments": list, "activity": list,
    "createdAt": str, "updatedAt": str,
}
REQUIRED_USER = {"username": str, "displayName": str, "role": str, "isActive": bool, "createdAt": str}
CREDENTIAL_KEYS = {"passwordHash", "salt", "iterations", "agentToken"}
VALID_ITEM_TYPES = {"epic", "story", "task", "bug", "subtask", "changeRequest", "job"}


def check_fields(problems, where, obj, required):
    if not isinstance(obj, dict):
        problems.append(f"{where}: expected an object")
        return
    for name, expected in required.items():
        if name not in obj:
            problems.append(f"{where}: missing '{name}'")
        elif not isinstance(obj[name], expected) or (expected is int and isinstance(obj[name], bool)):
            problems.append(f"{where}: '{name}' should be {expected.__name__}")


def find_credentials(problems, value, where="root"):
    if isinstance(value, dict):
        for key, child in value.items():
            if key in CREDENTIAL_KEYS:
                problems.append(f"{where}: credential field '{key}' must never be in a backup")
            find_credentials(problems, child, f"{where}.{key}")
    elif isinstance(value, list):
        for index, child in enumerate(value):
            find_credentials(problems, child, f"{where}[{index}]")


def main(path):
    with open(path, encoding="utf-8") as handle:
        document = json.load(handle)
    problems = []
    check_fields(problems, "backup", document, REQUIRED_TOP)
    if isinstance(document, dict):
        if document.get("format") != "kyjue-backup":
            problems.append("backup: format must be 'kyjue-backup'")
        for p_index, project in enumerate(document.get("projects", [])):
            where = f"projects[{p_index}]"
            check_fields(problems, where, project, REQUIRED_PROJECT)
            for i_index, item in enumerate(project.get("items", []) if isinstance(project, dict) else []):
                item_where = f"{where}.items[{i_index}]"
                check_fields(problems, item_where, item, REQUIRED_ITEM)
                if isinstance(item, dict) and item.get("type") not in VALID_ITEM_TYPES:
                    problems.append(f"{item_where}: unknown type '{item.get('type')}'")
        for u_index, user in enumerate(document.get("users", [])):
            check_fields(problems, f"users[{u_index}]", user, REQUIRED_USER)
    find_credentials(problems, document)
    if problems:
        print(f"{path}: {len(problems)} problem(s)")
        for problem in problems:
            print(f"  - {problem}")
        return 1
    print(f"{path}: backup format OK")
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("usage: check_backup.py <backup.json>")
        sys.exit(2)
    sys.exit(main(sys.argv[1]))
