import Foundation
import Testing
@testable import OpenSketcherCore

@MainActor
@Suite struct FeatureFlagsTests {
    private func makeStore() -> UserDefaults {
        let name = "flags-test-\(UUID().uuidString)"
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        return store
    }

    @Test func defaultsFollowTheRegistry() {
        let flags = FeatureFlags(configuration: .debug, store: makeStore(), forcing: nil)
        for flag in FeatureFlag.allCases where flag.requires == nil {
            #expect(flags.isEnabled(flag) == flag.defaultValue(in: .debug))
        }
        #expect(!flags.isEnabled(.ackDrivenTransfer))
    }

    @Test func brightnessIsOffInReleaseUntilRangeIsKnown() {
        #expect(!FeatureFlags(configuration: .release, store: makeStore(), forcing: nil)[.brightnessControl])
        #expect(FeatureFlags(configuration: .debug, store: makeStore(), forcing: nil)[.brightnessControl])
    }

    @Test func overridesPersistAndClear() {
        let store = makeStore()
        let flags = FeatureFlags(configuration: .testFlight, store: store, forcing: nil)
        flags.setOverride(false, for: .textTool)
        #expect(!flags[.textTool])
        #expect(!FeatureFlags(configuration: .testFlight, store: store, forcing: nil)[.textTool])
        flags.setOverride(nil, for: .textTool)
        #expect(flags[.textTool])
        #expect(flags.override(for: .textTool) == nil)
    }

    @Test func releaseIgnoresOverrides() {
        let store = makeStore()
        FeatureFlags(configuration: .debug, store: store, forcing: nil).setOverride(false, for: .demoMode)
        let release = FeatureFlags(configuration: .release, store: store, forcing: nil)
        #expect(release[.demoMode])
        release.setOverride(false, for: .demoMode)
        #expect(release[.demoMode])
    }

    @Test func dependentFlagFollowsItsParent() {
        let flags = FeatureFlags(configuration: .debug, store: makeStore(), forcing: nil)
        #expect(flags[.sequenceBuildUp])
        flags.setOverride(false, for: .sequences)
        #expect(!flags[.sequenceBuildUp])
    }

    @Test func forcingWinsOverEverything() {
        let store = makeStore()
        let on = FeatureFlags(configuration: .release, store: store, forcing: .allOn)
        let off = FeatureFlags(configuration: .debug, store: store, forcing: .allOff)
        for flag in FeatureFlag.allCases {
            #expect(on[flag])
            #expect(!off[flag])
        }
    }

    @Test func everyFlagHasASummary() {
        for flag in FeatureFlag.allCases { #expect(!flag.summary.isEmpty) }
    }
}
