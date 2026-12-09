import Foundation
import Observation

/// Answers "is this feature on?" for the whole app. Views read this; nothing else
/// decides whether a feature is reachable.
@MainActor
@Observable
public final class FeatureFlags {
    /// Forces every flag one way, ignoring defaults and overrides. CI runs the
    /// suite once with `.allOn` and once with `.allOff` (SPEC §11.2).
    public enum Forcing: String, Sendable {
        case allOn = "all-on"
        case allOff = "all-off"
    }

    /// Environment variable read by `forcingFromEnvironment()`.
    public nonisolated static let environmentKey = "OPEN_SKETCHER_FLAGS"
    private nonisolated static let overridePrefix = "featureFlag.override."

    public let configuration: BuildConfiguration
    public let forcing: Forcing?
    @ObservationIgnored private let store: UserDefaults
    private var overrides: [FeatureFlag: Bool] = [:]

    public init(
        configuration: BuildConfiguration,
        store: UserDefaults = .standard,
        forcing: Forcing? = FeatureFlags.forcingFromEnvironment()
    ) {
        self.configuration = configuration
        self.store = store
        self.forcing = forcing
        guard configuration.allowsRuntimeOverrides else { return }
        for flag in FeatureFlag.allCases {
            if let value = store.object(forKey: Self.overridePrefix + flag.rawValue) as? Bool {
                overrides[flag] = value
            }
        }
    }

    public nonisolated static func forcingFromEnvironment() -> Forcing? {
        ProcessInfo.processInfo.environment[environmentKey].flatMap(Forcing.init(rawValue:))
    }

    public func isEnabled(_ flag: FeatureFlag) -> Bool {
        if let forcing { return forcing == .allOn }
        if let parent = flag.requires, !isEnabled(parent) { return false }
        return overrides[flag] ?? flag.defaultValue(in: configuration)
    }

    public subscript(flag: FeatureFlag) -> Bool { isEnabled(flag) }

    /// The runtime override for a flag, if one is set.
    public func override(for flag: FeatureFlag) -> Bool? { overrides[flag] }

    /// Sets or clears (nil) a runtime override. Ignored in Release builds.
    public func setOverride(_ value: Bool?, for flag: FeatureFlag) {
        guard configuration.allowsRuntimeOverrides else { return }
        overrides[flag] = value
        let key = Self.overridePrefix + flag.rawValue
        if let value { store.set(value, forKey: key) } else { store.removeObject(forKey: key) }
    }

    public func clearAllOverrides() {
        for flag in FeatureFlag.allCases { setOverride(nil, for: flag) }
    }
}
