# Kyjue AI agents: how to use them and how to make them better

Kyjue is built by people and AI agents working together. This folder explains the four agents the project uses, how they fit together, and how to improve each one when it gets something wrong.

For how people and agents hand work to each other, and how to add an agent, see [WORKFLOW.md](WORKFLOW.md).

## The four agents

| Agent | Job | Writes to | Can merge or approve? |
|---|---|---|---|
| [kyjue-epic-writer](kyjue-epic-writer.md) | Writes Epic tickets | `~/Documents/kyjue-agent-tickets/epics/` | No |
| [kyjue-story-writer](kyjue-story-writer.md) | Writes Story, Task, Sub-task, Bug, Change Request, and Job tickets | `~/Documents/kyjue-agent-tickets/<type>/` | No |
| [kyjue-developer](kyjue-developer.md) | Changes code for one platform and opens a merge request | A branch on GitLab and a merge request | No |
| [kyjue-reviewer](kyjue-reviewer.md) | Reads a merge request and posts a review note | A note on the merge request | No |

Agent definitions live in `~/.claude/agents/` on the owner's Mac. They are not in this repository yet. See "Open decisions" below.

## How the work flows

1. **Write the ticket.** Ask the epic writer or story writer for a ticket. The agent writes a Markdown file and runs `scripts/check_ticket.py` on it. The file must print PASS before the agent replies.
2. **Create the work item.** The ticket becomes a GitLab issue or an app work item. This step is done by a person for now.
3. **Build the change.** Ask the developer agent to work on one issue for one platform. It creates a branch named with the issue number, builds, and opens a merge request that closes the issue.
4. **Review.** Ask the reviewer agent to read the merge request and post a note with a verdict.
5. **Decide.** A person reads the note and the diff, approves in GitLab, and merges. No agent approves or merges.

## Shared rules

- **Ticket rules** are in `docs/ticket-types.md`. The checker enforces the rules that can be checked by a script. Anything else is a judgment the agent and the reviewer must make.
- **The checker** is `scripts/check_ticket.py`. Run it on any ticket file:

  ```
  python3 scripts/check_ticket.py <file.md>
  ```

  It exits 0 when the file passes and 1 when it fails. It lists each broken rule.
- **Fixtures** are in `docs/agents/fixtures/`. The `good-*` files must pass and the `bad-*` files must fail. Run both sets after any change to an agent or to the checker:

  ```
  python3 scripts/check_ticket.py docs/agents/fixtures/good-*.md   # expect exit 0
  python3 scripts/check_ticket.py docs/agents/fixtures/bad-*.md    # expect exit 1
  ```

  This is a validation check, not a test suite. The project defers its test suite (see `CLAUDE.md`).
- **Nobody approves or merges except a person.** This is a hard rule for every agent.
- **Tokens** are read from `~/.config/secrets/` only inside the command that needs them. They are never printed, pasted, or committed.

## How to make an agent better

Every agent gets better by the same loop. Use it instead of editing on a hunch.

1. **Run the agent on a real request** and keep the output.
2. **Name the failure exactly.** Write one sentence: "It did X, and the rule says Y." If you cannot name the rule, the rule is missing.
3. **Pick the fix that matches the failure:**
   - *The output broke a rule the checker can test.* Add the check to `scripts/check_ticket.py`, and add a `bad-*` fixture that shows the failure.
   - *The output broke a rule a script cannot test.* Make the rule explicit in the agent's definition, with the reason for it, not just a capital-letter MUST.
   - *The agent invented a fact.* Tighten the "do not invent" rule and say where the missing value should go.
   - *The agent was vague.* Add a concrete example of the good version to the agent's definition.
4. **Edit the agent definition** in `~/.claude/agents/<name>.md`. Keep it under about 3,000 words. Remove rules that do not change behavior.
5. **Re-run the same request.** Compare the new output with the old one. Run both fixture sets.
6. **Record the change** in the agent's page under "Change history".

Keep one change per edit, so you can tell which change helped.

## Open decisions

These are not decided. Each one affects how agents are used.

1. **Where the agent definitions live.** They are on one Mac only. Copying them into `.claude/agents/` in this repository would let other contributors use them. Confirm before copying, since `.claude/` also holds local settings that must stay out of git.
2. **Whose name the agent pushes under.** The developer agent pushes with the owner's SSH key, so the owner's account appears as the author. Giving the agent its own HTTPS identity would fix this.
3. **GitLab `main` is behind GitHub `main`.** Until the two match, merge requests show unrelated changes. Merge request 2 is an example.
4. **The Mac runner only runs protected branches.** A merge request from an unprotected branch does not run the macOS build job. The reviewer must check build output by hand until this changes.
5. **Agents for other work.** Ticket triage, sprint planning, and assigning work are not covered by an agent yet.

## Change history

- 2026-12-05: First four agents written. Checker extended to cover every ticket type and the estimate rules. Developer build step fixed to write the log the warning count reads. Epic writer now runs the checker before replying.
