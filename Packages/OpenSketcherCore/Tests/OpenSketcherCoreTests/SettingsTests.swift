import Foundation
import SketcherKit
import Testing
@testable import OpenSketcherCore

@MainActor
@Suite struct AppSettingsTests {
    @Test func defaultsAreFitAndNormal() {
        let settings = AppSettings(store: TestDefaults.make())
        #expect(settings.defaultFitMode == .fit && settings.transferSpeed == .normal)
    }

    @Test func changesPersistAndReset() {
        let defaults = TestDefaults.make()
        let settings = AppSettings(store: defaults)
        settings.defaultFitMode = .fill
        settings.transferSpeed = .careful
        let reloaded = AppSettings(store: defaults)
        #expect(reloaded.defaultFitMode == .fill && reloaded.transferSpeed == .careful)
        reloaded.reset()
        #expect(AppSettings(store: defaults).defaultFitMode == .fit)
        #expect(AppSettings(store: defaults).transferSpeed == .normal)
    }

    @Test func unreadableStoredValuesFallBackToDefaults() {
        let defaults = TestDefaults.make()
        defaults.set("sideways", forKey: "settings.defaultFitMode")
        defaults.set(42, forKey: "settings.transferSpeed")
        let settings = AppSettings(store: defaults)
        #expect(settings.defaultFitMode == .fit && settings.transferSpeed == .normal)
    }

    @Test func speedsMapToTheSessionTimings() {
        #expect(TransferSpeed.normal.timing == TransferTiming.normal)
        #expect(TransferSpeed.careful.timing == TransferTiming.careful)
        #expect(TransferSpeed.allCases.count == 2)
    }
}

@MainActor
@Suite struct ProjectorRegistryTests {
    private let first = UUID()
    private let second = UUID()
    private let third = UUID()

    @Test func startsEmpty() {
        let registry = ProjectorRegistry(store: TestDefaults.make())
        #expect(registry.projectors.isEmpty && registry.active == nil && registry.activeID == nil)
    }

    @Test func rememberingMakesAProjectorActive() {
        let registry = ProjectorRegistry(store: TestDefaults.make())
        registry.remember(id: first, name: "smART_sketcher2.0")
        registry.remember(id: second, name: "  ")
        #expect(registry.projectors.map(\.id) == [first, second])
        #expect(registry.activeID == second)
        #expect(registry.projectors[1].name == second.uuidString) // never an empty name
        registry.setActive(first)
        #expect(registry.active?.name == "smART_sketcher2.0")
        registry.setActive(third) // unknown: ignored
        #expect(registry.activeID == first)
    }

    @Test func reconnectingKeepsTheUsersName() {
        let registry = ProjectorRegistry(store: TestDefaults.make())
        registry.remember(id: first, name: "smART_sketcher2.0")
        registry.rename(first, to: " Playroom ")
        registry.rename(first, to: "   ") // ignored
        registry.remember(id: first, name: "smART_sketcher2.0")
        #expect(registry.projectors == [RememberedProjector(id: first, name: "Playroom")])
    }

    @Test func forgettingTheActiveOneFallsBackToAnother() {
        let registry = ProjectorRegistry(store: TestDefaults.make())
        registry.remember(id: first, name: "A")
        registry.remember(id: second, name: "B")
        registry.forget(second)
        #expect(registry.projectors.map(\.id) == [first] && registry.activeID == first)
        registry.forget(first)
        #expect(registry.projectors.isEmpty && registry.activeID == nil)
    }

    @Test func theListSurvivesARelaunch() {
        let defaults = TestDefaults.make()
        let registry = ProjectorRegistry(store: defaults)
        registry.remember(id: first, name: "A")
        registry.remember(id: second, name: "B")
        registry.setActive(first)
        registry.rename(second, to: "Bedroom")
        let reloaded = ProjectorRegistry(store: defaults)
        #expect(reloaded.projectors.map(\.name) == ["A", "Bedroom"] && reloaded.activeID == first)
        reloaded.forgetAll()
        #expect(ProjectorRegistry(store: defaults).projectors.isEmpty)
        #expect(ProjectorRegistry(store: defaults).activeID == nil)
    }
}
