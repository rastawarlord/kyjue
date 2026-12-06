import SwiftUI
import SwiftData

/// Gate in front of the app: first-run setup, then sign-in, then the main window.
/// On macOS every screen here carries the Settings gear, so Settings is reachable from any window.
/// On iPad and iPhone the gear opens an in-app settings sheet instead.
struct RootView: View {
    @Query private var users: [AppUser]
    @State private var session = AuthSession.shared
    @State private var showingSettings = false

    var body: some View {
        Group {
            if session.current != nil {
                // iPad gets its gear inside MainNavigationView's toolbar, so it is not added here.
                MainNavigationView()
            } else if users.isEmpty {
                FirstRunView()
                    .toolbar { settingsButton }
            } else {
                LoginView()
                    .toolbar { settingsButton }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .kyjueSignOut)) { _ in
            session.signOut()
        }
        #if os(iOS)
        .sheet(isPresented: $showingSettings) { IOSSettingsView() }
        #endif
        // The app name is already in the menu bar; keep the title bar free of it.
        .navigationTitle("")
    }

    private var platformGearPlacement: ToolbarItemPlacement {
        #if os(macOS)
        .primaryAction
        #else
        .topBarLeading
        #endif
    }

    @ToolbarContentBuilder
    private var settingsButton: some ToolbarContent {
        // Mac keeps the gear on the trailing side; iPad puts it at the top left, as the user asked.
        ToolbarItem(placement: platformGearPlacement) {
            #if os(macOS)
            SettingsLink { Label("Settings", systemImage: "gearshape") }
                .help("Settings")
            #else
            Button { showingSettings = true } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .help("Settings")
            #endif
        }
    }
}
