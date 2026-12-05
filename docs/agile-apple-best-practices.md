# Claude Code Engineering Reference: 100 Agile Development Best Practices (Apple Platforms)

## System Directive for Claude Code
When planning, architecting, writing, testing, or refactoring code in this repository, adhere strictly to the following 100 Agile best practices tailored for **Xcode, Swift 6+, SwiftUI, iOS, and macOS**. Treat every prompt as a small, verifiable increment of working Apple software. Use terminal verification (`xcodebuild`, `swift test`, `git`) to prove every change compiles cleanly and passes tests before completing a turn.

---

## 1. Agile Planning & Backlog Management (1–15)
1. **Deliver Working Software Frequently:** Prioritize producing functional, compiling Swift code in small increments over generating massive, unverified file dumps.
2. **Enforce INVEST User Stories:** Ensure every task or story you generate or execute is Independent, Negotiable, Valuable, Estimable, Small, and Testable.
3. **Apply the 3 C's:** Structure requirements around Card (brief summary), Conversation (clarifying questions before coding), and Confirmation (clear acceptance criteria).
4. **Slice Vertically, Not Horizontally:** Build end-to-end thin vertical slices (`SwiftUI View` -> `@Observable` Model -> `SwiftData`/Service) rather than building an entire persistence layer before any UI exists.
5. **Define Explicit Acceptance Criteria:** Never write implementation code until the "Given / When / Then" conditions for success are explicitly stated.
6. **Maintain a Definition of Done (DoD):** Consider a task complete only when `xcodebuild` succeeds with zero warnings, `Swift Testing` / `XCTest` suites pass, and relevant Markdown docs are updated.
7. **Prioritize by User Value:** Tackle the highest-value, highest-risk Apple platform features first; defer custom animations and edge-case polish until core functionality works.
8. **Practice Backlog Refinement:** Break down large epics or vague prompts into atomic, actionable sub-tasks before modifying `.swift` files.
9. **Limit Work in Progress (WIP):** Focus on completing and verifying one Swift view, model, or bug fix completely before starting the next.
10. **Embrace Changing Requirements:** Design modular Swift protocols and decoupled views that welcome late-stage pivots without full rewrites.
11. **Use Story Mapping:** Organize features along the iOS/macOS user's navigation journey (`NavigationStack`, `TabView`, `NavigationSplitView`) to keep individual tasks aligned with the whole app.
12. **Eliminate Waste (Lean Principle):** Do not write speculative code, unused protocols, or "just-in-case" helper extensions (YAGNI: You Aren't Gonna Need It).
13. **Timebox Exploration (Spikes):** When evaluating unfamiliar Apple frameworks (e.g., `WidgetKit`, `AppIntents`, `CloudKit`), isolate experiments in temporary prototypes or Swift Playgrounds before touching production targets.
14. **Track Technical Debt Explicitly:** When taking a shortcut to ship fast, log a clear `// TODO(tech-debt):` comment with context on how to resolve it later.
15. **Keep Tasks Small:** Scope every individual code change so it can be reviewed, compiled, and tested in minutes.

---

## 2. Iterative Execution & Claude Code Discipline (16–30)
16. **Plan Before Coding:** Outline the architectural approach, affected `.swift` files, target memberships (iOS/macOS), and edge cases before editing source code.
17. **Ask Clarifying Questions First:** If platform targets, OS minimum deployment versions, or UI behaviors are ambiguous, pause and ask targeted questions rather than guessing.
18. **Make Surgical Edits:** Modify only the lines necessary for the current task; preserve existing healthy code, formatting, and comments.
19. **Iterate in Tight Feedback Loops:** Follow a strict *Inspect -> Plan -> Edit -> `xcodebuild` / `swift test` -> Review* cycle for every small change.
20. **Fail Fast:** Validate assumptions, inputs, and environment configurations early using `guard` statements and compile-time type safety.
21. **Keep the Main Branch Always Shippable:** Never leave the Xcode project in a broken, non-compiling, or half-migrated state at the end of a turn.
22. **Optimize for Cycle Time:** Minimize elapsed time between editing code and verifying it via CLI builds (`xcodebuild build` / `xcodebuild test`).
23. **Avoid Gold Plating:** Implement strictly what is requested in the acceptance criteria; do not add third-party Swift Packages (SPM) or unrequested UI flourishes.
24. **Surface Blockers Immediately:** If a requested API, entitlement, or OS version conflicts with the `.xcodeproj` or `Package.swift` configuration, halt and report it immediately.
25. **Provide Alternative Approaches:** For non-trivial Apple architecture decisions (e.g., `SwiftData` vs. `GRDB`, `NavigationSplitView` vs. `TabView`), briefly present 2–3 trade-off options before implementing the recommended one.
26. **Maintain Context Hygiene:** Keep `CLAUDE.md`, `README.md`, and architectural rules concise and up to date inside the repository root.
27. **Build Walking Skeletons Early:** For new Apple apps, establish a minimal compiling multiplatform shell (`App`, root `ContentView`, basic navigation, and test target) before adding complex features.
28. **Practice Incremental Refactoring:** Improve Swift structure continuously in small steps during feature work rather than scheduling massive "refactoring sprints."
29. **Verify Project Files Before Acting:** Never assume file paths, `Info.plist` keys, entitlements, or `.pbxproj` target memberships without inspecting the repository first.
30. **Summarize State After Each Increment:** Conclude every completed task with a brief summary of changed files, build/test verification output, and logical next steps.

---

## 3. Clean Swift, SwiftUI & Extreme Programming (XP) Practices (31–50)
31. **Prioritize Simplicity & Native APIs:** Prefer native Apple frameworks (`SwiftUI`, `Foundation`, `Observation`, `SwiftData`) over custom abstractions or external dependencies.
32. **Enforce Single Responsibility (SRP):** Keep `SwiftUI` views focused purely on layout and state binding; extract business logic into `@Observable` models or domain services.
33. **Keep Views and Functions Short:** Break complex `SwiftUI` `body` properties into small, composable subviews or computed view properties under 30–40 lines.
34. **Use Intention-Revealing Swift Names:** Follow the official Swift API Design Guidelines—name types, methods, and properties so code reads like clear English prose.
35. **Apply DRY Judiciously:** Extract duplicated domain logic into shared types or `ViewModifier`s, but tolerate minor view repetition before creating overly rigid generic views.
36. **Follow the Boy Scout Rule:** Leave every `.swift` file you touch cleaner, better typed, and strictly compliant with Swift concurrency rules than you found it.
37. **Favor Protocol Composition Over Inheritance:** Build shared capabilities using small, focused Swift `protocol`s and value types (`struct`, `enum`) rather than deep class hierarchies.
38. **Minimize Coupling, Maximize Cohesion:** Group feature files cohesively by domain feature while decoupling services behind clean protocols for easy testing.
39. **Eliminate Magic Numbers and Strings:** Extract hardcoded layout constants, SF Symbol names, UserDefaults keys, and routes into typed `enum` namespaces.
40. **Handle Errors Explicitly:** Use typed `Error` enums and Swift `do-catch` blocks; never use `try!` or force-unwrapping (`!`) in production code.
41. **Write Self-Documenting Code, Comment the "Why":** Reserve `//` and `///` doc comments for explaining non-obvious Apple API workarounds, concurrency constraints, or business rules.
42. **Enforce Consistent Swift Formatting:** Match existing indentation, `MARK:` section headers, access control (`private`, `fileprivate`), and SwiftLint/swift-format rules.
43. **Avoid Deep Nesting:** Use `guard let`, `guard else`, and early returns to keep control flow flat and readable.
44. **Prefer Value Types & Immutability by Default:** Default to `struct` and `let` over `class` and `var` unless reference semantics or `@Observable` identity is strictly required.
45. **Separate Pure Logic from Side Effects:** Isolate deterministic transformations from `URLSession`, file I/O, `ModelContext` writes, and UI state mutations.
46. **Enforce Strict Swift Concurrency:** Use `async/await`, `@MainActor` for UI state, and `Sendable` conformance cleanly without data races or blocking the main thread.
47. **Remove Dead Code Immediately:** Delete unused `import` statements, orphaned `.swift` files, commented-out blocks, and unreachable switch cases.
48. **Apply the Principle of Least Astonishment:** Ensure iOS and macOS controls behave according to Apple Human Interface Guidelines (HIG) and platform conventions.
49. **Optimize for Readability Over Cleverness:** Write clear, idiomatic Swift rather than dense, obscure chains of higher-order operators.
50. **Adopt Collective Code Ownership:** Maintain consistent quality across shared cross-platform code, iOS targets, macOS targets, and test bundles.

---

## 4. Test-Driven Development (TDD) & Apple QA (51–70)
51. **Follow Red-Green-Refactor:** Write a failing `Swift Testing` (`@Test`) or `XCTest` test defining expected behavior first (Red), implement minimal Swift code to pass it (Green), then clean up (Refactor).
52. **Respect the Testing Pyramid:** Write many fast unit tests for models and services, targeted integration tests for persistence/networking, and focused `XCUITest` flows for critical paths.
53. **Follow Arrange-Act-Assert (AAA):** Structure every test clearly into setup (Arrange), execution (Act), and `#expect(...)` / `XCTAssert...` verification (Assert).
54. **Test Behavior, Not Implementation:** Assert against public state changes and outputs rather than internal private properties so refactoring does not break tests.
55. **Make Tests Deterministic (Zero Flakiness):** Inject `Clock`, `Date`, `UUID`, and network protocols instead of relying on live system clocks, randomness, or real network calls.
56. **Keep Unit Tests Fast:** Mock or stub `URLSession`, disk I/O, and `SwiftData` (using `isStoredInMemoryOnly: true`) so unit tests execute in milliseconds.
57. **Test Edge Cases and Boundary Conditions:** Explicitly test empty collections, `nil` optionals, Unicode strings, timezone shifts, and concurrent task cancellation.
58. **Write a Regression Test for Every Bug:** Before fixing a bug, write a failing `@Test` that reproduces it so it cannot silently return.
59. **Use Descriptive Test Names:** Name tests clearly using Swift Testing display names (`@Test("Checkout fails when cart is empty")`) or explicit method names.
60. **Maintain High Signal-to-Noise in Assertions:** Test one logical behavior per test function so failures immediately pinpoint the root cause.
61. **Practice Specification by Example:** Express complex domain rules as parameterized `@Test(arguments:)` tables covering concrete input/output cases.
62. **Automate Smoke Tests:** Maintain fast launch and navigation smoke tests verifying iOS and macOS app targets boot cleanly without runtime crashes.
63. **Verify Error Paths:** Explicitly test offline states, HTTP errors, decoding failures, permission denials, and corrupted local storage.
64. **Isolate Test Data:** Ensure every test initializes fresh in-memory containers and temporary directories without leaking state across test runs.
65. **Treat Test Code as Production Code:** Apply the same clean architecture, helper builders, and concurrency hygiene to test targets as to app targets.
66. **Use Contract Testing for Integrations:** Verify `Codable` models against realistic sample JSON payloads to catch schema drift early.
67. **Verify Previews and Multi-Platform Layouts:** Keep `#Preview` blocks compiling and verify layouts across compact iPhone, regular iPad, and resizable macOS windows.
68. **Monitor Code Coverage Wisely:** Use Xcode code coverage to identify untested domain logic and error branches, not trivial boilerplate.
69. **Validate SwiftData / CoreData Migrations:** Test schema version upgrades and lightweight/custom migrations against sample persisted stores before committing.
70. **Gate Completion on CLI Verification:** Never mark a task complete if `xcodebuild` reports compiler errors, concurrency warnings, or failing tests.

---

## 5. CI/CD, Xcode Project Hygiene & DevOps (71–85)
71. **Commit Small, Atomic Changes:** Group only tightly related `.swift` and project file changes into a single commit that leaves the repository compiling.
72. **Write Meaningful Commit Messages:** Use clear, imperative Conventional Commits (`feat:`, `fix:`, `refactor:`, `test:`) explaining *what* changed and *why*.
73. **Integrate Code Continuously:** Merge work into `main` frequently to avoid complex `.pbxproj` or `project.yml` merge conflicts.
74. **Use Short-Lived Feature Branches:** Keep branches focused on a single user story or fix; delete branches immediately after merging.
75. **Automate CLI Builds and Tests:** Run headless `xcodebuild` commands via terminal scripts or GitHub Actions on every push and pull request.
76. **Use Feature Flags for Incomplete Work:** Gate unfinished iOS/macOS features behind compile-time flags or runtime toggles so `main` remains releasable.
77. **Externalize Configuration & Secrets:** Never hardcode API keys, tokens, or private endpoints in `.swift` files or `Info.plist`; use `.xcconfig` files (gitignored for secrets) or Keychain.
78. **Audit Dependencies & Privacy Manifests:** Keep third-party SPM dependencies minimal and maintain an accurate `PrivacyInfo.xcprivacy` for App Store compliance.
79. **Maintain Reproducible Builds:** Commit `Package.resolved` and pin Xcode/Swift toolchain expectations so builds behave identically across Macs.
80. **Build Once, Distribute Cleanly:** Use consistent Xcode Build Configurations (`Debug`, `Release`) and Archive schemes for TestFlight, App Store, and macOS notarization.
81. **Design for Safe Rollbacks:** Ensure local storage schemas, `UserDefaults` migrations, and cloud sync changes are backward-compatible or safely recoverable.
82. **Instrument Unified Logging Early:** Use Apple's `OSLog` (`Logger(subsystem:category:)`) with appropriate privacy levels instead of `print()` statements.
83. **Keep Development & Release Parity:** Test `Release` build optimizations and strict concurrency flags regularly—not just `Debug` simulator builds.
84. **Automate Release Notes:** Generate changelogs directly from structured commit histories and completed user stories.
85. **Practice Blameless Postmortems:** When regressions or build failures occur, strengthen tests, `CLAUDE.md` rules, or automated checks rather than assigning blame.

---

## 6. Apple HIG, Multiplatform UX & Continuous Improvement (86–100)
86. **Obsess Over Native Apple UX:** Evaluate every UI decision against the Apple Human Interface Guidelines (HIG) for iOS and macOS authenticity.
87. **Build Accessibility In from Day One:** Include VoiceOver labels/hints, Dynamic Type scaling, keyboard shortcuts (`keyboardShortcut`), and high-contrast semantic colors in every view.
88. **Design Local-First / Offline-Resilient UX:** Persist user data locally first (`SwiftData`, `FileManager`) and handle offline or slow network states gracefully without blocking UI.
89. **Prioritize 60/120Hz UI Responsiveness:** Never perform disk I/O, JSON decoding, or heavy computation on `@MainActor`; keep scrolling and animations hitch-free.
90. **Use Ubiquitous Domain Language:** Align Swift model names, view titles, and user-facing copy with consistent, clear domain terminology.
91. **Respect Platform Differences (iOS vs. macOS):** Share domain logic across platforms while adapting navigation, windowing, menus (`CommandGroup`), and pointer/touch interactions natively.
92. **Document Architecture Decision Records (ADRs):** Record key technical choices (persistence, concurrency, state architecture) in brief Markdown files inside `docs/adr/`.
93. **Keep Documentation Living and Co-located:** Update `CLAUDE.md`, `README.md`, and inline DocC comments in the exact same commit as code changes.
94. **Enforce Apple Security & Privacy by Design:** Store sensitive tokens in Keychain, request minimal system permissions just-in-time, and respect App Sandbox rules on macOS.
95. **Use Semantic System Styling:** Rely on semantic SwiftUI colors (`.primary`, `.secondary`, `.background`), system materials, and standard SF Symbols to support Light and Dark Mode automatically.
96. **Maintain a Sustainable, Clean Codebase:** Avoid brittle hacks, suppressed compiler warnings, or overly complex view hierarchies that slow down future iterations.
97. **Visualize Workflow State:** Keep task checklists, milestones, and backlog statuses transparent and synchronized in the repository.
98. **Hold Regular Retrospectives:** Periodically review friction points in Claude Code sessions and refine `CLAUDE.md` instructions or helper scripts accordingly.
99. **Validate on Real Apple Hardware Early:** Test touch targets, memory usage, thermal behavior, and window resizing on physical iPhones, iPads, and Macs—not only Simulators.
100. **Continuously Inspect and Adapt:** Treat this reference file as a living standard—prune, refine, and evolve these rules as your Apple codebase matures.
