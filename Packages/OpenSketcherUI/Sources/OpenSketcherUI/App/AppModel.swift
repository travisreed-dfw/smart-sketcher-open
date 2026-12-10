import Foundation
import SwiftData
import OpenSketcherCore
import SketcherKit
import SwiftUI

/// The app's long-lived objects, created once at launch and handed to every screen.
/// Views read these; nothing else constructs them.
@MainActor
@Observable
public final class AppModel {
    public let flags: FeatureFlags
    public let settings: AppSettings
    public let projectors: ProjectorRegistry
    public let entitlements: Entitlements
    public let pro: ProPreferences
    public let fonts: FontPreferences
    public let library: LibraryStore
    public let projector: ProjectorModel
    public let cartridges: CartridgesModel

    /// A short message for the user (an import that failed, a save that didn't work).
    /// The root view shows it and clears it.
    public var notice: String?
    /// The heading for `notice`; nil means the general "Something Went Wrong".
    public var noticeTitle: String?
    /// Goes up each time a send was asked for with no projector chosen. The root view
    /// watches it and takes the person to the Projector screen (SPEC §3.1).
    public private(set) var projectorPrompts = 0
    /// The item currently being rendered and sent, for progress on its screen.
    public private(set) var sendingItemID: UUID?

    public init(
        flags: FeatureFlags, settings: AppSettings, projectors: ProjectorRegistry,
        entitlements: Entitlements, pro: ProPreferences, fonts: FontPreferences, library: LibraryStore,
        projector: ProjectorModel, cartridgeStore: CartridgeStore
    ) {
        self.fonts = fonts
        self.flags = flags
        self.settings = settings
        self.projectors = projectors
        self.entitlements = entitlements
        self.pro = pro
        self.library = library
        self.projector = projector
        cartridges = CartridgesModel(store: cartridgeStore, projector: projector)
    }

    /// The real app: on-disk Library, StoreKit, Bluetooth.
    public static func live(
        configuration: BuildConfiguration, alternateIconNames: [String] = []
    ) throws -> AppModel {
        let flags = FeatureFlags(configuration: configuration)
        let files = LibraryFiles()
        return assemble(
            flags: flags, defaults: .standard, proStore: StoreKitProStore(),
            container: try LibraryStore.makeContainer(files: files), files: files,
            central: BLECentral(), alternateIconNames: alternateIconNames
        )
    }

    /// Everything in memory and no Bluetooth: for tests, previews, and as the
    /// fallback if the on-disk Library cannot be opened.
    public static func inMemory(
        flags: FeatureFlags, proStore: any ProStore, defaults: UserDefaults,
        alternateIconNames: [String] = [], central: any ProjectorCentral = DemoCentral()
    ) throws -> AppModel {
        let files = LibraryFiles(
            root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        )
        return assemble(
            flags: flags, defaults: defaults, proStore: proStore,
            container: try LibraryStore.makeContainer(files: files, inMemory: true), files: files,
            central: central, alternateIconNames: alternateIconNames
        )
    }

    private static func assemble(
        flags: FeatureFlags, defaults: UserDefaults, proStore: any ProStore,
        container: ModelContainer, files: LibraryFiles, central: any ProjectorCentral,
        alternateIconNames: [String]
    ) -> AppModel {
        let settings = AppSettings(store: defaults)
        let projectors = ProjectorRegistry(store: defaults)
        let entitlements = Entitlements(store: proStore, defaults: defaults)
        let pro = ProPreferences(
            entitlements: entitlements, flags: flags, store: defaults, alternateIconNames: alternateIconNames
        )
        let library = LibraryStore(container: container, files: files, flags: flags, settings: settings)
        let projector = ProjectorModel(
            central: central, memory: projectors, flags: flags, timing: { settings.transferSpeed.timing }
        )
        return AppModel(
            flags: flags, settings: settings, projectors: projectors, entitlements: entitlements,
            pro: pro, fonts: FontPreferences(store: defaults), library: library, projector: projector,
            cartridgeStore: CartridgeStore(root: files.root)
        )
    }

    /// Whether the Cartridges screen exists at all (SPEC §3.7).
    public var offersCartridges: Bool { flags[.cartridges] }

    // MARK: Launch and scene changes

    /// Leaves Bluetooth alone: touching it makes the system ask for permission, and
    /// that waits until the user looks for a projector (SPEC §3.4).
    public func start() {
        entitlements.start()
    }

    /// Brings in anything the Share extension left for us (SPEC §6).
    public func ingestInbox() async {
        guard flags[.shareExtensionIngest] else { return }
        let result = await library.ingestInbox()
        if let failure = result.failures.first {
            report(failure)
        } else if !result.imported.isEmpty {
            Announcer.say(tr("Shared pictures added to your Library: %@", "\(result.imported.count)"))
        }
    }

    // MARK: The one send path

    /// Renders an item through the one pipeline and sends it to the active
    /// projector. Every Send button in the app ends here.
    @discardableResult
    public func send(_ item: Item) async -> Bool {
        do {
            return await send(try await library.renderer.frame(for: item), itemID: item.id)
        } catch {
            report(error)
            return false
        }
    }

    @discardableResult
    public func send(_ frame: Frame, itemID: UUID? = nil) async -> Bool {
        guard projector.activeProjector != nil else {
            projectorPrompts += 1
            noticeTitle = tr("Choose a Projector First")
            notice = tr("Nothing was sent. Find your projector here, or try the app without one.")
            return false
        }
        sendingItemID = itemID
        defer { sendingItemID = nil }
        Announcer.say(tr("Sending to projector"))
        let arrived = await projector.send(frame)
        if arrived { Announcer.say(tr("Sent to projector")) }
        return arrived
    }

    // MARK: Messages

    public func report(_ error: any Error) {
        noticeTitle = nil
        notice = (error as? SketcherError)?.userMessage ?? UserMessage.text(for: error)
    }

    /// Runs a throwing action and shows its error, if any.
    public func attempt(_ action: () throws -> Void) {
        do { try action() } catch { report(error) }
    }

    public func attempt(_ action: () async throws -> Void) async {
        do { try await action() } catch { report(error) }
    }
}
