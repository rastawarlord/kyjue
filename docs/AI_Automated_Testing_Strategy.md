AI Automated Testing Strategy Reference


Instructions for the AI

When reviewing the user's application code, architecture, or pull requests, consult this document to determine which automated testing types (often a combination of multiple types) should be scripted and integrated into Continuous Integration (CI) pipelines.
1. Analyze the Code & Pipeline Context: Inspect the provided source files, state management, database/persistence layers, API boundaries, UI components, and build scripts.
2. Select a Multi-Layered Automated Mix: A single test type rarely provides safe CI coverage. Combine fast, isolated checks (the base of the test pyramid) with targeted integration, UI, and non-functional automation based on the triggers below.
3. Design CI-Ready Test Plans: Recommend concrete automated test suites, explain why each type fits the code, identify flakiness risks, and suggest where in the CI pipeline each suite should run (e.g., on every commit vs. nightly).

Automated Testing Matrix: Functional vs. Non-Functional

Automated testing uses scripts and tools to execute repeatable test suites quickly and reliably across continuous integration pipelines—covering both Functional behavior and Non-Functional quality gates.

Category	Automated Technique	Primary Purpose in CI	When to Apply (Code Triggers)	Typical CI Execution Stage
Functional
	Automated Unit Testing	Verifies individual functions, methods, and state logic in isolation using mocks/stubs.	Pure functions, business rules, data models, parsers, view models, and state reducers.	Every commit / Pre-merge (Fast: seconds)
Functional
	Automated Integration Testing	Verifies that modules, databases, file systems, and APIs interact properly without mocks at the boundary.	Local database queries/migrations, REST/GraphQL clients, repository patterns, and multi-service flows.	Every commit / Pull Request (Medium: 1–3 mins)
Functional
	Automated End-to-End (E2E) / UI Testing	Automates real user interactions across the full compiled app to validate critical workflows.	Core user journeys (onboarding, CRUD lifecycles, navigation flows, form submissions).	Pre-merge (critical paths) or Nightly (full suite)
Functional
	Automated Smoke & Regression Suites	Runs a fast sanity check on core features (smoke) and ensures updates haven't broken existing features (regression).	Refactoring shared utilities, upgrading OS/SDK dependencies, or cutting release candidates.	Smoke: Post-build
Regression: Pre-release / Nightly
Functional
	Contract / Schema Testing	Automatically verifies that API payloads or serialized data formats match expected schemas.	JSON/XML serialization, external API integrations, local file format versioning, and IPC/MCP messages.	Every Pull Request
Non-Functional
	Automated Performance & Benchmark Testing	Tracks execution speed, memory footprint, frame rates, and query latency against baseline thresholds.	Large dataset filtering/sorting, list scrolling, background sync, file I/O, and cryptographic/parsing loops.	Nightly or Release Branch (prevent regressions)
Non-Functional
	Automated Security & Static Analysis (SAST)	Scans code and dependencies for vulnerabilities, hardcoded secrets, and unsafe memory/input patterns.	Authentication, encryption, file/network permissions, user input handling, and third-party packages.	Every Pull Request / CI Gate
Non-Functional
	Automated Accessibility (a11y) Audits	Programmatically checks UI trees for missing accessibility labels, contrast ratios, and focus order.	Custom UI views, interactive controls, dynamic typography, and screen-reader navigation.	Pull Request UI checks / Nightly
Non-Functional
	Automated Snapshot & Compatibility Testing	Captures rendered UI screenshots across device sizes, themes (light/dark), and OS versions to catch visual drift.	Design system components, responsive layouts, dark mode themes, and multi-device targets.	Pull Request / Pre-release matrix


Multi-Type Selection Rules for Claude

When formulating an automated testing strategy, enforce these rules:
• Follow the Automation Pyramid: Prioritize high coverage with fast Automated Unit Tests first, supplement with Automated Integration Tests at storage/network boundaries, and reserve Automated E2E/UI Tests strictly for high-value user journeys to keep CI pipelines fast and flake-free.
• Pair Bug Fixes with Automated Regression Tests: Whenever fixing a bug or modifying existing logic, require an automated test that reproduces the exact failure before confirming the fix.
• Automate Non-Functional Gates Where Risk Exists:
	• If code parses untrusted files, network data, or credentials → Add Automated Security / Fuzz / SAST checks.
	• If code processes large collections or renders complex views → Add Automated Performance Benchmarks.
	• If code alters UI layouts or themes → Add Automated Snapshot & Accessibility audits.
• Guard Against CI Flakiness: Explicitly flag asynchronous code, system clocks, network calls, and file I/O that require deterministic mocks, dependency injection, or isolated test containers in CI.

Required Output Format from AI

When responding to the user's code with an automated testing strategy, structure your response as follows:
1. Recommended Automated Test Mix: List the selected Functional and Non-Functional automated test types.
2. Code-to-Test Mapping: Map specific files, classes, or functions to each automated test type and explain the rationale.
3. CI Pipeline Execution Plan: Group the recommended suites by pipeline trigger (On Commit, On Pull Request, Nightly / Pre-Release).
4. Concrete Test Cases & Anti-Flakiness Notes: Provide specific test scenarios (happy path, edge cases, failure states) and note any dependencies that must be mocked or isolated for deterministic CI runs.