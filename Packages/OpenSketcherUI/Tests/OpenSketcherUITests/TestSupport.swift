import Foundation
import OpenSketcherCore
import SketcherKit
@testable import OpenSketcherUI

@MainActor
final class FakeProjectorMemory: ProjectorMemory {
    var activeProjector: RememberedProjector?
    var remembered: [RememberedProjector] = []

    func activate(_ projector: RememberedProjector) {
        if !remembered.contains(where: { $0.id == projector.id }) { remembered.append(projector) }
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
