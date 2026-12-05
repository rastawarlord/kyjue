# kyjue-reviewer

Reads a GitLab merge request, checks it against the project's rules and against the issue it closes, and posts one review note. It never approves, merges, closes, or edits the branch.

- **Definition:** `~/.claude/agents/kyjue-reviewer.md` (owner's Mac only)
- **Reads with:** the agent's bot token in `~/.config/secrets/gitlab_agent_token`, used only inside each command
- **Ownership rules:** `.gitlab/CODEOWNERS`

## How to use it

Give the merge request number:

```
Use kyjue-reviewer on merge request 2.
```

If you give no number, the agent lists open merge requests and asks which one.

The agent reads, in this order: the linked issue and its acceptance criteria, the description, the changed files and their owners, the full diff, and the build evidence. Then it posts one note with a verdict, must-fix items, should-fix items, and what it checked.

## What correct output looks like

- A verdict of **Ready for a person to approve**, **Changes needed**, or **Not ready**.
- Must-fix items that name a file and line, and say why it blocks release. A broken build, a missing role check, a secret, a data-loss path, or a failed acceptance criterion.
- A list of files that need an owner's review, taken from `.gitlab/CODEOWNERS`. Any change to `Shared/`, `project.yml`, `scripts/`, or `.gitlab-ci.yml` needs a person.
- A statement that the build was seen. The agent must not claim a build passed without the build output.

## How to check it

Compare the note with the diff yourself, at least for the must-fix items. A reviewer agent can miss things, so the final decision stays with you.

## Verified so far

- The agent token reads merge requests. Checked on merge request 2 with `glab mr view` and `glab mr diff`. The token belongs to the project's bot account.
- Posting a note with `glab mr note` has not been run yet. It is a write, and it has not been tested on purpose.

## Known limits

- **Build evidence on merge requests is limited.** The macOS CI job does not run on unprotected branches (see the [developer page](kyjue-developer.md#known-limits)). The reviewer must ask for the build log, or run the build itself, before it says a build passed.
- **Scope on merge request 2.** Its diff includes changes from the GitHub catch-up. The reviewer should list those as a scope must-fix until GitLab's `main` matches GitHub's.
- **It reads the diff but does not run the app.** It cannot tell whether the change looks right on screen.

## How to make it better

Follow the loop in [README](README.md#how-to-make-an-agent-better). The reviewer is the easiest agent to improve by looking at what it missed:

- **It missed a real bug.** Find the bug, then name the category it belongs to (role check, data loss, text limit, and so on). Add that category to "What to check" with one concrete example.
- **It flagged style as must-fix.** Move the item to "Should fix", and make the must-fix list short. Add a rule that style never blocks.
- **It said a build passed without evidence.** Make the build-evidence rule a hard stop, and add the instruction to quote the `BUILD SUCCEEDED` line.
- **It posted more than one note.** Repeat the one-note rule in the reply format.

## Change history

- 2026-12-05: Created. Read-only commands verified on merge request 2 with the agent token. Note posting not yet tested.
