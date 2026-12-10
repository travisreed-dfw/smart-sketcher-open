import OpenSketcherCore
import OpenSketcherUI
import SwiftUI

/// The app's entry point. This target is deliberately thin (AGENTS.md): it
/// creates the long-lived objects and hands them to the views. No app logic
/// belongs here.
@main
struct OpenSketcherApp: App {
    // MARK: Composition root

    @State private var app = AppModel.launch(configuration: .current, alternateIconNames: Self.alternateIconNames)

    /// Alternate icons are an iOS and iPadOS feature (SPEC §7); the names match
    /// `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` in project.yml.
    private static var alternateIconNames: [String] {
        #if os(iOS)
        IconNames.alternates
        #else
        []
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView(app: app)
        }
        .commands {
            AppCommands(app: app)
        }

        #if os(macOS)
        Settings {
            SettingsWindow(app: app)
        }
        #endif
    }
}
