# Contributing to Kyjue

Thank you for helping. Kyjue is built by people and by AI agents, and the same rules apply to both.

## Before you start

1. **Find or open an issue.** Every change starts from a ticket with acceptance criteria. The ticket rules are in [docs/ticket-types.md](docs/ticket-types.md).
2. **Read the platform scope.** Only the macOS app is being built now. Changes to the iPhone, iPad, or Watch targets wait until the project asks for them.

## Making a change

1. Branch from `main`. Name the branch with the issue number first, for example `12-sprint-rollover`.
2. Keep each commit small and atomic. Each commit must leave the project compiling.
3. Use [Conventional Commits](https://www.conventionalcommits.org/): `feat:`, `fix:`, `refactor:`, `test:`, `docs:`, or `chore:`, followed by a short imperative summary.
4. Build the macOS app and confirm there are no warnings from Kyjue code:

   ```
   xcodegen generate
   xcodebuild -project Kyjue.xcodeproj -scheme kyjue-Mac -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
   ```

5. Check for secrets before you commit. Never commit tokens, keys, passwords, or personal data, including in test files and examples.
6. Open a merge request into `main`. Include `Closes #<issue number>` in the description.

## Code standards

- Swift 6 with strict concurrency.
- `@MainActor` for UI state.
- No force unwraps and no `try!` in production code.
- Use `Logger`, not `print`.
- Changes to the shared services that check permissions need a second look. Read [docs/agents/WORKFLOW.md](docs/agents/WORKFLOW.md) for the gates.

## Review

- Every merge request needs at least one approval from another member before it merges.
- Changes to `Shared/`, `project.yml`, `scripts/`, and the pipeline file need a review from a project owner, as listed in `.gitlab/CODEOWNERS`.
- People approve and merge changes. AI agents may open merge requests and post review notes, but they do not approve or merge.

## Changes made by AI agents

Agent changes follow the same rules. Agents must name themselves in the merge request, link the issue, and attach build output. See [docs/agents/README.md](docs/agents/README.md) for the agents in use.

## Authorship and names

Contributors may appear as authors under any name or handle they choose, including a pseudonym. Add yourself to the `authors` list in `CITATION.cff` in the same merge request if you want to be cited. Do not add anyone else's name without their agreement.

## Reporting problems

Open an issue with the steps to reproduce, what you expected, and what happened. Do not include tokens, passwords, or personal data in an issue.
