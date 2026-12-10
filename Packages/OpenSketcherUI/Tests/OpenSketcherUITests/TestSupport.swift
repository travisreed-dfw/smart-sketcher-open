import Foundation
import OpenSketcherCore
import SketcherKit
@testable import OpenSketcherUI

@MainActor
final class FakeProjectorMemory: ProjectorMemory {
    var activeProjector: RememberedProjector?
    var remembered: [RememberedProjector] = []

    func activate(id: UUID, name: String) {
        let projector = RememberedProjector(id: id, name: name)
        if !remembered.contains(where: { $0.id == id }) { remembered.append(projector) }
        activeProjector = projector
    }
}

@MainActor
func makeFlags(_ overrides: [FeatureFlag: Bool] = [:]) -> FeatureFlags {
    let name = "ui-tests-\(UUID().uuidString)"
    let store = UserDefaults(suiteName: name)!
    store.removePersistentDomain(forName: name)
    let flags = FeatureFlags(configuration: .debug, store: store, forcing: nil)
    for (flag, value) in overrides { flags.setOverride(value, for: flag) }
    return flags
}

/// Waits (briefly) for an asynchronous UI-model update.
@MainActor
func eventually(_ condition: @MainActor () -> Bool) async -> Bool {
    for _ in 0..<200 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

/// A stand-in for the App Store.
final class FakeProStore: ProStore, @unchecked Sendable {
    var entitled = false
    var familyShared = false

    func entitlement() async -> ProEntitlement? {
        entitled ? (familyShared ? .familyShared : .purchased) : nil
    }
    func displayPrice() async -> String? { "$4.99" }
    func purchase() async throws -> PurchaseOutcome {
        entitled = true
        return .purchased
    }
    func restore() async throws {}
    func entitlementChanges() -> AsyncStream<Void> { AsyncStream { _ in } }
}

@MainActor
func makeApp(_ overrides: [FeatureFlag: Bool] = [:], store: FakeProStore = FakeProStore()) throws -> AppModel {
    let name = "ui-tests-app-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return try AppModel.inMemory(
        flags: makeFlags(overrides), proStore: store, defaults: defaults, alternateIconNames: IconNames.alternates
    )
}

/// A small valid PNG.
func samplePNG(width: Int = 32, height: Int = 24) -> Data {
    let frame = Frame.solid(red: 200, green: 40, blue: 40)
    return ImageImporter.pngData(frame.cgImage()!)!
}
