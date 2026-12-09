import OpenSketcherUI
import SwiftUI

/// The app's entry point. This target is deliberately thin (AGENTS.md): it
/// creates the long-lived objects and hands them to the views. No app logic
/// belongs here.
@main
struct OpenSketcherApp: App {
    // MARK: Composition root

    // Create the app's long-lived objects here (feature flags, Library,
    // entitlements, session) and inject them into `RootView`. Build the flags
    // with `FeatureFlags(configuration: .current)`; see BuildConfiguration+Current.swift.

    var body: some Scene {
        WindowGroup {
            RootView()
        }

        // MARK: macOS Settings scene

        // Add the macOS `Settings { … }` scene here, inside `#if os(macOS)`
        // (SPEC §3.1), along with menu-bar `.commands`.
    }
}
