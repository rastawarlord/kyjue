# kyjue-developer

Changes the Kyjue code for one platform, checks it builds, and opens a GitLab merge request for a person to review. It never merges, approves, or pushes to `main`.

- **Definition:** `~/.claude/agents/kyjue-developer.md` (owner's Mac only)
- **Platforms:** macOS (`Apps/Mac`), iPhone (`Apps/iPhone`), iPad (`Apps/iPad`), Watch (`Apps/Watch`). Shared code (`Shared/`) can be changed for any platform, but the agent must say so and expect a close review.
- **Ownership rules:** `.gitlab/CODEOWNERS`

## Before you ask

1. **Have a ticket.** The agent will not start without one. Create the GitLab issue first, or ask the story writer for a ticket and file it.
2. **Make sure the working copy is clean.** The agent stops if it finds changes that are not its own. It will not stash, reset, or discard your changes.
3. **Know the platform.** One task, one platform. If the change needs two platforms, split it into two issues.

## How to use it

Name the issue and the platform:

```
Use kyjue-developer on issue #3, platform macOS. Acceptance criteria are in
the issue. Keep the change to Apps/Mac and the sprint service.
```

The agent then:

1. Reads the issue and the owners in `.gitlab/CODEOWNERS`.
2. Creates a branch named `<issue-number>-<short-kebab-summary>`.
3. Makes the smallest change that meets the criteria.
4. Runs `xcodegen generate` and the platform build. For macOS it writes the build log to `$TMPDIR/kyjue-build.log` and counts Kyjue warnings. The count must be 0.
5. Runs `scripts/check_admin_security.py` for macOS, and a secret scan on each changed file.
6. Commits in small Conventional Commits, with the two required trailers.
7. Pushes the branch to the `gitlab` remote and opens a merge request that contains `Closes #<number>`.

It replies with the branch name, the merge request URL, the files changed, the warning count, and any failure.

## What correct output looks like

- A branch named with the issue number, never `main`.
- A macOS build that prints `BUILD SUCCEEDED` and a warning count of 0.
- Commits that each compile, with the trailers `Co-Authored-By` and `Claude-Session`.
- A merge request that targets `main`, includes `Closes #<number>`, and lists the platform.
- A merge request note that says who pushed it. The owner's SSH key is used today, so the owner's name appears as the author.

## How to check it

Before you merge, check these yourself or ask the reviewer:

```
glab mr view <number> --comments
glab mr diff <number>
```

Confirm that the diff touches only the platform's folder, plus any Shared code the agent listed. If it touches anything else, send it back.

## Known limits

- **iPhone, iPad, and Watch builds fail today.** Their CI jobs are marked allowed-to-fail. The agent must report a failure and must not fix code it was not asked to fix.
- **Pushes use the owner's SSH key.** The agent is not a separate account yet. See "Open decisions" in the [README](README.md#open-decisions).
- **The macOS CI job does not run on an unprotected branch.** The Mac runner accepts only protected branches, so the agent's merge request has no build result from CI. The agent's own build output is the evidence for now.
- **Tests are deferred.** The agent does not add tests unless the ticket asks for them, and it does not run the UI tests.
- **Merge request 2 shows unrelated changes.** It was opened before GitLab's `main` caught up with GitHub's, so its diff includes the rename and the iPad and iPhone file moves. The reviewer must flag this as scope, not as the developer's fault.

## How to make it better

Follow the loop in [README](README.md#how-to-make-an-agent-better). Test each change on a throwaway issue before you trust it on real work.

- **It changed too much.** Add an explicit file list to the issue, and make the agent refuse changes outside it. Do not add more prose to the agent.
- **It skipped the build.** Make the verification steps a numbered gate, and state in the reply which gate failed.
- **It pushed under the wrong name.** Open decision 2 in the README. Fix the identity first, then update the push step.
- **It opened a merge request without a closing keyword.** Add the check to the reply format: the agent must paste the `Closes` line it used.

## Change history

- 2026-12-05: Created. Build step writes the log that the warning count reads. Records the push identity in the merge request. Build verified: macOS `kyjue-Mac` builds with 0 Kyjue warnings.
