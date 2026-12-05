#!/usr/bin/env python3
"""Checks that the admin panel's security rules are still in the source.

Run before every build (scripts/package-mac.sh). Exits 1 and names each broken rule,
so a build cannot ship with the admin panel unprotected.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
failures: list[str] = []


def read(relative: str) -> str:
    path = ROOT / relative
    if not path.exists():
        failures.append(f"missing file: {relative}")
        return ""
    return path.read_text(encoding="utf-8")


def body_of(source: str, signature: str) -> str | None:
    """The text of one function: from its signature to the next function, MARK, or end of type."""
    start = source.find(signature)
    if start < 0:
        return None
    rest = source[start + len(signature):]
    end = re.search(r"\n    (@discardableResult\n    )?(private )?static func |\n    // MARK|\n}", rest)
    return rest[: end.start()] if end else rest


def require(condition: bool, message: str) -> None:
    if not condition:
        failures.append(message)


ADMIN_SERVICE = "Shared/Services/AdminService.swift"
BACKUP_SERVICE = "Shared/Services/BackupService.swift"
ADMIN_WINDOW = "Apps/Mac/AdministratorWindow.swift"
ADMIN_PANEL = "Shared/Views/AdminPanelView.swift"
AUTH_SERVICE = "Shared/Services/AuthService.swift"

admin = read(ADMIN_SERVICE)
backup = read(BACKUP_SERVICE)
window = read(ADMIN_WINDOW)
auth = read(AUTH_SERVICE)

# 1. Every admin data action checks the signed-in role itself.
for name in ["rename(", "setDescription(", "delete(", "dumpItemsCSV(", "exportActivityLog(", "makeCrashBundle("]:
    body = body_of(admin, f"    static func {name}")
    require(body is not None, f"{ADMIN_SERVICE}: function {name} not found")
    require(body is not None and "requireAdministrator()" in body,
            f"{ADMIN_SERVICE}: {name} does not call requireAdministrator()")

# 2. Backup, restore, and pruning check the role too.
for signature in ["    static func makeBackup(", "    static func pruneBackups(", "    static func restore("]:
    body = body_of(backup, signature)
    require(body is not None, f"{BACKUP_SERVICE}: {signature.strip()} not found")
    require(body is not None and "AdminService.requireAdministrator()" in body,
            f"{BACKUP_SERVICE}: {signature.strip()} does not call AdminService.requireAdministrator()")

# 3. The role check itself compares against administrator only.
require("role == .administrator" in admin and "throw AdminError.notAdministrator" in admin,
        f"{ADMIN_SERVICE}: requireAdministrator must throw unless the signed-in role is administrator")

# 4. The window hides the panel from everyone else.
require("isAdministrator" in window and "ContentUnavailableView" in window,
        f"{ADMIN_WINDOW}: the panel must show a locked view unless the signed-in user is an administrator")

# 5. Account creation and activation are limited to administrators.
for signature in ["    static func createAccount(", "    static func setActive("]:
    body = body_of(auth, signature)
    require(body is not None and "canManageAccounts" in body,
            f"{AUTH_SERVICE}: {signature.strip()} must check canManageAccounts")

# 6. Spreadsheet cells are neutralized in both CSV and activity exports.
require("static func neutralize(" in admin, f"{ADMIN_SERVICE}: neutralize() is missing")
csv_body = body_of(admin, "    static func csvField(")
require(csv_body is not None and "neutralize(" in csv_body, f"{ADMIN_SERVICE}: csvField must call neutralize()")
neutral = body_of(admin, "    static func neutralize(") or ""
for trigger in ["=", "+", "-", "@"]:
    require(trigger in neutral, f"{ADMIN_SERVICE}: neutralize() must cover '{trigger}'")

# 7. Admin code never prints to the console or logs secrets.
for relative in [ADMIN_SERVICE, BACKUP_SERVICE, ADMIN_WINDOW, ADMIN_PANEL]:
    source = read(relative)
    require(re.search(r"\bprint\(", source) is None, f"{relative}: use Logger, not print()")
    for line_no, line in enumerate(source.splitlines(), 1):
        if re.search(r"privacy: \.public", line) and re.search(r"password|secret|token|hash|salt", line, re.I):
            failures.append(f"{relative}:{line_no}: secret value logged with privacy: .public")

if failures:
    print("Admin security check FAILED:")
    for item in failures:
        print(f"  - {item}")
    sys.exit(1)

print("Admin security check passed: role checks, spreadsheet safety, and logging rules are in place.")
