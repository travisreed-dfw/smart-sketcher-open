import OpenSketcherCore

extension BuildConfiguration {
    /// The configuration this binary was built with. The compilation conditions
    /// come from `Config/Debug.xcconfig`, `TestFlight.xcconfig` and
    /// `Release.xcconfig`; this is the only place they are read.
    static let current: BuildConfiguration = {
        #if DEBUG
            .debug
        #elseif TESTFLIGHT
            .testFlight
        #else
            .release
        #endif
    }()
}
