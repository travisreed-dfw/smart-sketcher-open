import Foundation

/// Where the app and its Share extension keep their shared files.
public enum AppGroup {
    /// Info.plist key (set in both targets from the xcconfig) holding the group id.
    public static let infoPlistKey = "OpenSketcherAppGroup"

    public static var identifier: String? {
        Bundle.main.object(forInfoDictionaryKey: infoPlistKey) as? String
    }

    /// The root folder for all app data: the app-group container when the build has
    /// one, otherwise Application Support (tests, previews, unsigned builds).
    public static func containerURL(fileManager: FileManager = .default) -> URL {
        if let identifier,
           let url = fileManager.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
            return url
        }
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("OpenSketcher", isDirectory: true)
    }
}
