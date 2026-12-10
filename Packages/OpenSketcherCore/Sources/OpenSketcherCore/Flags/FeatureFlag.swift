/// The one registry of feature flags (SPEC §11.3). Add a case here, give it a
/// summary and defaults, and guard the feature at its entry point.
public enum FeatureFlag: String, CaseIterable, Sendable, Identifiable {
    case textTool
    case fontLibrary
    case drawingCanvas
    case sequences
    case sequenceBuildUp
    case traceMode
    case svgImport
    case shareExtensionIngest
    case albumsView
    case findClipartLink
    case proPurchase
    case appearanceLock
    case alternateIcons
    case demoMode
    case brightnessControl
    case testPattern
    case autoReconnect
    case ackDrivenTransfer
    case cartridges

    public var id: String { rawValue }

    /// One line shown on the Developer screen.
    public var summary: String {
        switch self {
        case .textTool: "Text tool"
        case .fontLibrary: "Included and device fonts, favourites, recents"
        case .drawingCanvas: "Drawing canvas"
        case .sequences: "Sequence builder and player"
        case .sequenceBuildUp: "Auto-steps from stroke order"
        case .traceMode: "Photo-to-line-art in the Editor"
        case .svgImport: "SVG rasterisation on import"
        case .shareExtensionIngest: "Read the Share extension inbox"
        case .albumsView: "Tag-as-album view"
        case .findClipartLink: "\"Find clipart online\" row"
        case .proPurchase: "The Pro purchase UI"
        case .appearanceLock: "Light-only for free users"
        case .alternateIcons: "App icon picker"
        case .demoMode: "Virtual projector"
        case .brightnessControl: "Brightness slider"
        case .testPattern: "Send Test Pattern button"
        case .autoReconnect: "Reconnect on foreground"
        case .ackDrivenTransfer: "Faster ack-paced sends"
        case .cartridges: "Cartridges tab: remote control for the toy's lessons"
        }
    }

    /// Permanent flags are ones we may genuinely need to pull after release; the
    /// rest are removed once their feature has shipped stable.
    public var isPermanent: Bool {
        switch self {
        case .svgImport, .findClipartLink, .proPurchase, .appearanceLock, .demoMode: true
        default: false
        }
    }

    /// A flag that only makes sense when another one is on.
    public var requires: FeatureFlag? {
        switch self {
        case .sequenceBuildUp: .sequences
        case .fontLibrary: .textTool
        default: nil
        }
    }

    /// The compile-time default for a build configuration. Changing a line here and
    /// shipping a build is how a feature is switched off for users.
    public func defaultValue(in configuration: BuildConfiguration) -> Bool {
        switch self {
        case .ackDrivenTransfer:
            false // later optimisation, needs hardware data
        case .brightnessControl:
            configuration != .release // until the range is known from M0
        case .cartridges:
            configuration != .release // until it has been used on hardware from the app
        default:
            true
        }
    }
}

public enum BuildConfiguration: String, Sendable {
    case debug, testFlight, release

    /// Runtime overrides (the hidden Developer screen) exist everywhere except Release.
    public var allowsRuntimeOverrides: Bool { self != .release }
}
