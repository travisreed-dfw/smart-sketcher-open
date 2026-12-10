import Foundation
import Observation

/// The person's favourite fonts and the ones they used most recently (SPEC §3.5).
/// Kept on the device with the other settings.
@MainActor
@Observable
public final class FontPreferences {
    private enum Key {
        static let favourites = "fonts.favourites"
        static let recents = "fonts.recents"
    }

    /// How many recently used fonts are remembered.
    public static let recentLimit = 6

    @ObservationIgnored private let store: UserDefaults
    /// Favourites, oldest first.
    public private(set) var favourites: [TextFont]
    /// Recently used, newest first.
    public private(set) var recents: [TextFont]

    public init(store: UserDefaults = .standard) {
        self.store = store
        favourites = (store.stringArray(forKey: Key.favourites) ?? []).map(TextFont.init(id:))
        recents = (store.stringArray(forKey: Key.recents) ?? []).map(TextFont.init(id:))
    }

    public func isFavourite(_ font: TextFont) -> Bool {
        favourites.contains(font)
    }

    public func toggleFavourite(_ font: TextFont) {
        if let index = favourites.firstIndex(of: font) {
            favourites.remove(at: index)
        } else {
            favourites.append(font)
        }
        store.set(favourites.map(\.id), forKey: Key.favourites)
    }

    /// Call when a font is actually used: text was saved or sent with it.
    public func noteUsed(_ font: TextFont) {
        recents.removeAll { $0 == font }
        recents.insert(font, at: 0)
        if recents.count > Self.recentLimit { recents.removeLast(recents.count - Self.recentLimit) }
        store.set(recents.map(\.id), forKey: Key.recents)
    }

    public func reset() {
        favourites = []
        recents = []
        store.removeObject(forKey: Key.favourites)
        store.removeObject(forKey: Key.recents)
    }
}
