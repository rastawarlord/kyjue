# Kyjue agent and human workflow

This page sets how people and agents work together on Kyjue. It covers roles, the lanes work moves through, the handoffs between them, and the rules for adding a new agent. Start with the [agent index](README.md) for what each agent does.

## Principles

1. **A person decides; an agent proposes.** Agents write tickets, code, and review notes. Only a person approves a merge request, merges, changes access, or deletes anything.
2. **Work has a spec before it has code.** A ticket with acceptance criteria is the spec. No code starts without one.
3. **Every handoff leaves evidence.** Each step writes something a later reader can check: a ticket file, a branch, a build log, a review table.
4. **One agent, one job, one platform.** Narrow agents are easier to check and to improve than broad ones.
5. **Agents do not grade their own work.** The agent that writes code is never the one that approves it. A reviewer agent checks, and a person decides.

## Roles

| Role | Who | Does | Does not |
|---|---|---|---|
| Owner | Project owner (human) | Sets goals, approves, merges, manages access | Nothing is delegated away from the owner |
| Contributor (human) | Team members with GitLab access | Writes code and reviews, same as agents | Merges without owner sign-off |
| Writer agent | `kyjue-epic-writer`, `kyjue-story-writer` | Writes tickets to the spec rules | Writes code or approves |
| Builder agent | `kyjue-developer` | Changes code for one platform against one issue | Merges, approves, or changes settings |
| Reviewer agent | `kyjue-reviewer` | Checks the diff against the spec and the rules | Approves, merges, or edits the branch |

## Lanes

Work moves through these lanes. The GitLab labels already in the project map to them.

| Lane | Entry rule | Exit rule | Labels |
|---|---|---|---|
| **Idea** | Someone states a goal | Goal is written as an Epic or Story | none |
| **Ready** | Ticket passes the checker, has acceptance criteria, and has an owner | Owner moves it to build | `feature` or `bug` |
| **Build** | Builder agent or a contributor has a branch | Merge request is open and CI has run or build evidence is attached | `agent` if an agent builds it |
| **Review** | Merge request is open | Reviewer note is posted, and every criterion is Met | `needs-review` |
| **Done** | Owner approved and merged | Issue closes through `Closes #N` | none |
| **Blocked** | Work cannot continue | Blocker is named and has an owner | `blocked` |

## Handoffs

Each arrow is a handoff. Each one has a required artifact.

1. **Owner → Writer agent.** The owner gives an outcome, users, and dates. Artifact: a ticket file that passes `scripts/check_ticket.py`.
2. **Writer → Owner.** The writer lists open questions with owners. The owner answers them. Artifact: the ticket's Open questions or Notes, updated.
3. **Owner → Builder agent.** The owner names one issue and one platform. Artifact: an issue with acceptance criteria.
4. **Builder → Reviewer.** The builder opens a merge request that closes the issue and attaches build output. Artifact: a merge request with `Closes #N` and a warning count.
5. **Reviewer → Owner.** The reviewer posts a spec table and a verdict. Artifact: one note on the merge request.
6. **Owner → Merge.** The owner reads the note and the diff, approves in GitLab, and merges. Artifact: the merged merge request.

If the reviewer says **Changes needed**, the builder fixes the same branch, and the reviewer checks again. A third round means the owner decides whether to split the issue or step in.

## Gates

A change moves forward only when it clears these gates.

| Gate | Check | Who |
|---|---|---|
| Ticket ready | `check_ticket.py` prints PASS; acceptance criteria exist | Writer agent, then owner |
| Build green | macOS build prints `BUILD SUCCEEDED` with 0 Kyjue warnings | Builder agent, verified by reviewer |
| Spec met | Every acceptance criterion is Met in the reviewer's table | Reviewer agent, verified by owner |
| Ownership | Changes to `Shared/`, `project.yml`, `scripts/`, and `.gitlab-ci.yml` have a human review | Owner, per `CODEOWNERS` |
| Secrets clean | No tokens, keys, or emails in the diff | Builder agent and reviewer |
| Owner approval | Approved in GitLab by a person | Owner |

## Adding an agent

Every new agent follows the same steps, so the team can read and improve all of them the same way.

1. **Name the job in one sentence**, and name the lane it works in. If it needs two lanes, split it into two agents.
2. **Write the definition** in `~/.claude/agents/kyjue-<name>.md` with frontmatter `name`, `description` (say when to use it and when not), and `tools` (the fewest it needs). Never give an agent the power to approve, merge, or change access.
3. **Write the how-to** in `docs/agents/kyjue-<name>.md`, using the same sections as the existing pages: purpose, how to use, correct output, how to check, known limits, how to make it better, change history.
4. **Add a checker or fixture** for the output, if its output is a file. A `good-*` and a `bad-*` fixture is the minimum.
5. **Add a row to the registry** below, and link the how-to.
6. **Run the agent on one real request** and record the result in the change history.

### Registry

| Agent | Lane | Input | Output | Status |
|---|---|---|---|---|
| kyjue-epic-writer | Idea → Ready | Outcome, users, dates | Epic file | Built, checked by fixtures |
| kyjue-story-writer | Idea → Ready | Behavior, role, platform | Story, Task, Sub-task, Bug, Change Request, or Job file | Built, checked by fixtures |
| kyjue-developer | Build | Issue number, platform | Branch and merge request | Built; build verified on macOS |
| kyjue-reviewer | Review | Merge request number | Spec table and verdict note | Built; read verified, note not yet posted |

## Next agents to build

These are the agents the workflow needs next. Each is one lane and one job.

- **Spec reviewer for tickets.** Reads a ticket before it moves to Ready. Checks that each criterion can be tested and that no two criteria conflict.
- **Platform reviewers.** One for macOS, and later one each for iPhone, iPad, and Watch, so each reviewer knows its platform's rules.
- **Security reviewer.** Checks role checks, text limits, export protection, and secret handling, on every merge request that touches `Shared/Services/`.
- **Test writer.** Writes tests for a spec, only when the owner turns tests back on. Tests are deferred now.
- **Triage agent.** Sorts new issues into lanes and labels them. Asks the owner when unsure.

## Change history

- 2026-12-05: First version. Roles, lanes, handoffs, gates, and the agent registry.
