import Foundation
import Observation
import SketcherKit

/// How patiently images are sent (SPEC §3.2). A user setting, not a feature flag.
public enum TransferSpeed: String, Codable, CaseIterable, Sendable {
    case normal, careful

    /// The pacing the send session uses for this speed.
    public var timing: TransferTiming {
        switch self {
        case .normal: .normal
        case .careful: .careful
        }
    }
}

/// The user's general settings, kept in UserDefaults.
@MainActor
@Observable
public final class AppSettings {
    private enum Key {
        static let defaultFitMode = "settings.defaultFitMode"
        static let transferSpeed = "settings.transferSpeed"
    }

    @ObservationIgnored private let store: UserDefaults

    /// How a newly imported image is placed in the frame.
    public var defaultFitMode: FitMode {
        didSet { store.set(defaultFitMode.rawValue, forKey: Key.defaultFitMode) }
    }

    public var transferSpeed: TransferSpeed {
        didSet { store.set(transferSpeed.rawValue, forKey: Key.transferSpeed) }
    }

    public init(store: UserDefaults = .standard) {
        self.store = store
        defaultFitMode = store.string(forKey: Key.defaultFitMode).flatMap(FitMode.init(rawValue:)) ?? .fit
        transferSpeed = store.string(forKey: Key.transferSpeed).flatMap(TransferSpeed.init(rawValue:)) ?? .normal
    }

    /// Back to the values a new install has.
    public func reset() {
        defaultFitMode = .fit
        transferSpeed = .normal
    }
}
