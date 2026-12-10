import OpenSketcherCore
import SwiftUI

extension AppModel {
    /// What the app target calls at launch. If the Library on disk cannot be opened
    /// the app still starts, with a Library that lasts until it quits, and says so.
    public static func launch(configuration: BuildConfiguration, alternateIconNames: [String]) -> AppModel {
        do {
            return try live(configuration: configuration, alternateIconNames: alternateIconNames)
        } catch {
            // Without even a temporary Library there is nothing the app can show.
            // swiftlint:disable:next force_try
            let fallback = try! inMemory(
                flags: FeatureFlags(configuration: configuration), proStore: StoreKitProStore(),
                defaults: .standard, alternateIconNames: alternateIconNames
            )
            fallback.notice = tr("Your Library couldn't be opened, so anything you add now won't be kept. Restart the app, and if this keeps happening, report a problem from Settings.")
            return fallback
        }
    }

    /// Imports files handed to the app from outside: a drop on the Mac Dock icon or
    /// "Open With". Same import path as everything else.
    public func open(_ urls: [URL]) async {
        for url in urls where url.isFileURL {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            await attempt {
                let data = try Data(contentsOf: url)
                try await library.importImage(
                    data, suggestedName: url.deletingPathExtension().lastPathComponent, source: .dragAndDrop
                )
            }
        }
    }
}

extension IconNames {
    /// The seven Pro alternates, in the order the picker shows them.
    public static let alternates = ["Ocean", "Sunset", "Mint", "Grape", "Bubblegum", "Midnight", "Gold"].map { prefix + $0 }
}

/// Menu-bar commands (SPEC §3.1). Screen-specific shortcuts (import, paste, send)
/// are declared on the controls themselves so there is one definition of each.
public struct AppCommands: Commands {
    let app: AppModel
    @Environment(\.openURL) private var openURL

    public init(app: AppModel) {
        self.app = app
    }

    public var body: some Commands {
        CommandGroup(replacing: .help) {
            Button(tr("Open Sketcher Source Code")) { openURL(ProjectLinks.source) }
            Button(tr("Report a Problem")) { openURL(ProjectLinks.issues) }
        }
        CommandMenu(tr("Projector")) {
            Button(tr("Send Last Image Again")) { Task { await app.projector.resend() } }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(app.projector.lastSentFrame == nil)
            Button(tr("Clear Projector")) { Task { await app.projector.clear() } }
                .disabled(app.projector.activeProjector == nil)
            Divider()
            Button(tr("Connect")) { Task { await app.projector.connect() } }
                .disabled(app.projector.activeProjector == nil || app.projector.isConnected)
            Button(tr("Disconnect")) { Task { await app.projector.disconnect() } }
                .disabled(!app.projector.isConnected)
        }
    }
}

#if os(macOS)
/// The Mac's Settings window.
public struct SettingsWindow: View {
    let app: AppModel

    public init(app: AppModel) {
        self.app = app
    }

    public var body: some View {
        NavigationStack {
            SettingsView(app: app)
        }
        .frame(minWidth: 520, minHeight: 560)
        .tint(Palette.accent)
        .preferredColorScheme(app.pro.resolvedAppearance.colorScheme)
    }
}
#endif
