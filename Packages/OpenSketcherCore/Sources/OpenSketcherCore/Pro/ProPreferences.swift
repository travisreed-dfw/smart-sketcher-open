import Foundation
import Observation

/// The appearance a Pro user can pick (SPEC §7).
public enum AppearanceSetting: String, Codable, CaseIterable, Sendable {
    case system, light, dark
}

/// What the app should actually show. The UI maps this to `preferredColorScheme`
/// (`followSystem` is nil there) or `NSApp.appearance`.
public enum ResolvedAppearance: Equatable, Sendable {
    case followSystem, light, dark
}

/// Pro's cosmetic choices — appearance and app icon — and the rules for who gets
/// them. The stored values survive losing Pro only until `resetToDefaults()` runs,
/// which a revocation triggers.
@MainActor
@Observable
public final class ProPreferences {
    private enum Key {
        static let appearance = "pro.appearance"
        static let icon = "pro.iconName"
    }

    @ObservationIgnored private let entitlements: Entitlements
    @ObservationIgnored private let flags: FeatureFlags
    @ObservationIgnored private let store: UserDefaults
    /// The alternate icons' asset names, as declared by the app target.
    public let alternateIconNames: [String]

    /// The Pro user's choice. Free users can hold a value here but it is not applied.
    public private(set) var appearanceSetting: AppearanceSetting
    /// The chosen alternate icon; nil is the standard icon.
    public private(set) var selectedIconName: String?

    public init(
        entitlements: Entitlements, flags: FeatureFlags, store: UserDefaults = .standard,
        alternateIconNames: [String] = []
    ) {
        self.entitlements = entitlements
        self.flags = flags
        self.store = store
        self.alternateIconNames = alternateIconNames
        appearanceSetting = store.string(forKey: Key.appearance).flatMap(AppearanceSetting.init(rawValue:)) ?? .system
        let icon = store.string(forKey: Key.icon)
        selectedIconName = alternateIconNames.contains { $0 == icon } ? icon : nil
        entitlements.onRevocation { [weak self] in self?.resetToDefaults() }
    }

    // MARK: Appearance

    /// The rule itself (SPEC §7 and the `appearanceLock` flag):
    /// - Pro: their own setting.
    /// - Free, lock on: light, whatever the device says.
    /// - Free, lock off: follow the device. This is the spec's ready-made fallback.
    public nonisolated static func resolve(
        setting: AppearanceSetting, isPro: Bool, lockEnabled: Bool
    ) -> ResolvedAppearance {
        guard isPro else { return lockEnabled ? .light : .followSystem }
        switch setting {
        case .system: return .followSystem
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// What to apply to the app's windows right now.
    public var resolvedAppearance: ResolvedAppearance {
        Self.resolve(
            setting: appearanceSetting, isPro: entitlements.isPro, lockEnabled: flags.isEnabled(.appearanceLock)
        )
    }

    /// Whether the appearance picker is usable.
    public var canChooseAppearance: Bool { entitlements.isPro }

    /// Whether Settings shows the Pro offer at all. Off hides every trace of it.
    public var showsProOffer: Bool { flags.isEnabled(.proPurchase) && !entitlements.isPro }

    /// Ignored unless Pro is active.
    public func setAppearance(_ setting: AppearanceSetting) {
        guard canChooseAppearance else { return }
        appearanceSetting = setting
        store.set(setting.rawValue, forKey: Key.appearance)
    }

    // MARK: App icon

    /// Whether Settings shows the icon picker.
    public var showsIconPicker: Bool { flags.isEnabled(.alternateIcons) && !alternateIconNames.isEmpty }
    public var canChooseIcon: Bool { showsIconPicker && entitlements.isPro }

    /// The icon the app should be wearing: the choice when it may be used, else nil
    /// (the standard icon). The UI passes this to `setAlternateIconName`.
    public var activeIconName: String? { canChooseIcon ? selectedIconName : nil }

    /// Picks an alternate icon by name, or nil for the standard one. Ignored unless
    /// Pro is active, the picker is on, and the name is one of `alternateIconNames`.
    public func selectIcon(_ name: String?) {
        guard canChooseIcon, name == nil || alternateIconNames.contains(where: { $0 == name }) else { return }
        selectedIconName = name
        store.set(name, forKey: Key.icon)
    }

    /// Light theme and the standard icon: where a refund or revocation leaves the app.
    public func resetToDefaults() {
        appearanceSetting = .system
        selectedIconName = nil
        store.removeObject(forKey: Key.appearance)
        store.removeObject(forKey: Key.icon)
    }
}
