import SwiftUI

/// About, shown at the bottom of Settings → General. It explains what Kyjue is, why it was built this way,
/// how the code is organized, and the decisions behind the rules. Everything here is written from the
/// project's own rules and code, so it stays accurate as a record of how the app was designed.
struct AboutSettingsSection: View {
    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        return "Version \(short) (build \(build))"
    }

    var body: some View {
        Section {
            LabeledContent("Kyjue", value: version)
            LabeledContent("Platform", value: "macOS 15 or later")
            LabeledContent("Network", value: "None. Kyjue makes no network connections.")

            DisclosureGroup("What Kyjue is") {
                AboutText("""
                Kyjue is a planning and service-management app for teams, including teams that include AI agents. \
                It tracks work as tickets, and shows that work on a Kanban board, a backlog, sprints, program increments, \
                epics, and a timeline.

                Work items come in seven types: Epic, Story, Task, Sub-task, Bug, Change Request, and Job. Each type has its \
                own fields. Stories take story points. Tasks and Sub-tasks take hours. Epics, Bugs, Change Requests, and Jobs \
                take no estimate. Bugs carry a severity from Critical (red) to Low (green), so the most serious problems stand out.

                Every work item moves through the same five steps: To Do, Blocked, In Progress, Review, and Done. A project can \
                add or remove steps. Moving an item to Done sets its resolution and date. Reopening it clears them.
                """)
            }

            DisclosureGroup("Why it exists") {
                AboutText("""
                Most planning tools assume every member of a team is a person with a login and a browser. Kyjue is built for \
                mixed teams, where AI agents take tickets, edit them, and hand work back, alongside people. So agents are a \
                first-class account role, not an afterthought.

                The app is local-first. Your projects, accounts, and history live on this Mac. There is no server to sign up \
                for and no account to create online. This keeps the data under your control and makes the app work offline.

                The macOS app comes first. The iPhone, iPad, and Apple Watch versions are planned for later, and they are \
                not part of this build.
                """)
            }

            DisclosureGroup("How time is planned") {
                AboutText("""
                Sprints are two weeks long. The day a sprint closes is backlog grooming. The next sprint starts the day after.

                Unfinished work rolls forward automatically. It moves to the top of the next sprint. If that sprint has no room, \
                the work goes to the Backlog.

                A program increment covers 90 days and holds up to six two-week sprints. Any leftover time stays empty, so the \
                team can plan the next increment without overlap.
                """)
            }

            DisclosureGroup("Accounts and roles") {
                AboutText("""
                Accounts are local to this Mac. There are three roles.

                Administrators manage the project and the people in it. They can create accounts and turn them on or off, run \
                backups and restores, export data, rename or delete the project, and make crash-report bundles.

                Users work on tickets, boards, and sprints.

                AI Agents can do everything a User can, including editing tickets and assigning them to agents or members. \
                They cannot do administrator tasks such as deleting a user or changing a password.

                Passwords and agent access tokens are stored only as PBKDF2-SHA256 hashes with 210,000 rounds. The app never \
                stores them in plain text. "Remember me" stores only the last username you signed in with.
                """)
            }

            DisclosureGroup("How the code is built") {
                AboutText("""
                Kyjue is written in Swift 6 with strict concurrency checking, using SwiftUI for the interface and SwiftData for \
                storage. Data lives in SwiftData models: Project, WorkItem, ItemComment, ActivityLog, WorkItemLink, Sprint, \
                ProgramIncrement, and AppUser.

                Every change to a work item goes through a service, never straight to the model. The main services are \
                WorkItemService, DependencyService, SprintService, AuthService, and ProjectRecents. Field changes are \
                recorded in each item's activity history.

                The Xcode project is generated from project.yml with XcodeGen. Shared code lives in Shared/, and the Mac app \
                lives in Apps/Mac/. Shared/Support holds the color palette, the appearance settings, and the layout helpers.

                The app has no network code. Crash reports are copied into a folder with the home folder path replaced by "~", \
                and nothing is sent anywhere.
                """)
            }

            DisclosureGroup("How long text is limited") {
                AboutText("""
                Long text fields, such as descriptions, goals, user stories, acceptance criteria, steps to reproduce, \
                and comments, accept up to 15,000 words, with a hard cap of 200,000 characters.

                An edit that goes over the limit is refused. The field shows a counter, so you can see how close you are. \
                Control characters are removed when you save. Line breaks and tabs are kept.

                Links in descriptions are clickable only when they use http or https. Other links show as plain text.
                """)
            }

            DisclosureGroup("How data is protected") {
                AboutText("""
                The rules are checked in more than one place, so a single missed check does not open a gap.

                Administrator actions check the signed-in role inside the service that performs them, not only in the \
                window. Backups, restores, exports, and project changes all make that check.

                CSV and activity-log exports protect spreadsheets. A cell that starts with =, +, -, or @ is written with a \
                leading apostrophe, so a spreadsheet shows it as text and does not run it as a formula.

                Before every build, a script checks that these rules are still in the source code. If one has been removed, \
                the build stops and names the rule.
                """)
            }

            DisclosureGroup("Design decisions") {
                AboutText("""
                Text sizes are set per account. Each person can choose a size for each kind of text, and the choice follows \
                them at sign-in.

                Status and priority colors are shared across the Backlog, the Kanban board, and Home, so one color means one \
                thing everywhere.

                The Timeline shows every item as a bar. The filled part of the bar is progress. Sprints appear as shaded bands, \
                and dependencies appear as lines between items. Motion can be turned off in the system Accessibility settings.

                Rules that were not agreed are not built in. Open questions stay open until the owner decides them.
                """)
            }

            DisclosureGroup("Quality and testing") {
                AboutText("""
                The goal is zero build warnings. Each build is numbered and kept for review.

                Unit tests exist for the core rules. The user interface tests are paused until the feature work is finished, \
                and the test suite is kept short on purpose.

                Changes are committed in small steps using Conventional Commits, and a secret scan runs before each commit.
                """)
            }
        } header: {
            Text("About Kyjue")
        } footer: {
            Text("Expand each topic to read how the app works and why it was designed that way.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Body text for an About topic: readable, selectable, and wrapped to the window width.
private struct AboutText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(Appearance.base(.body))
            .foregroundStyle(.secondary)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
    }
}
