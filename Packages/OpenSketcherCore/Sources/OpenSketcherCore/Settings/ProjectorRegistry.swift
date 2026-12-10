import Foundation
import Observation

/// A projector the user has connected to before. Apple platforms do not expose the
/// MAC address, so `id` is the `CBPeripheral.identifier` (SPEC §4.1).
public struct RememberedProjector: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: UUID
    /// The user's own name for it, local to this app.
    public var name: String

    public init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }
}

/// The projectors this app remembers and which one is active (SPEC §3.4, Settings →
/// Projectors). Kept in UserDefaults. The app only ever reconnects to one of these.
@MainActor
@Observable
public final class ProjectorRegistry {
    private enum Key {
        static let projectors = "projectors.remembered"
        static let active = "projectors.active"
    }

    @ObservationIgnored private let store: UserDefaults
    public private(set) var projectors: [RememberedProjector]
    public private(set) var activeID: UUID?

    public init(store: UserDefaults = .standard) {
        self.store = store
        let saved = store.data(forKey: Key.projectors)
            .flatMap { try? JSONDecoder().decode([RememberedProjector].self, from: $0) } ?? []
        projectors = saved
        let active = store.string(forKey: Key.active).flatMap(UUID.init(uuidString:))
        activeID = saved.contains { $0.id == active } ? active : saved.first?.id
    }

    public var active: RememberedProjector? { projectors.first { $0.id == activeID } }

    /// Records a projector the user picked and makes it the active one. Picking a
    /// known projector again keeps the name the user gave it.
    public func remember(id: UUID, name: String) {
        if !projectors.contains(where: { $0.id == id }) {
            projectors.append(RememberedProjector(id: id, name: Self.cleaned(name) ?? id.uuidString))
        }
        activeID = id
        persist()
    }

    public func setActive(_ id: UUID) {
        guard projectors.contains(where: { $0.id == id }) else { return }
        activeID = id
        persist()
    }

    /// Renames locally; an empty name is ignored.
    public func rename(_ id: UUID, to name: String) {
        guard let index = projectors.firstIndex(where: { $0.id == id }), let name = Self.cleaned(name) else { return }
        projectors[index].name = name
        persist()
    }

    /// Forgets a projector. If it was the active one, the first remaining becomes active.
    public func forget(_ id: UUID) {
        projectors.removeAll { $0.id == id }
        if activeID == id { activeID = projectors.first?.id }
        persist()
    }

    public func forgetAll() {
        projectors = []
        activeID = nil
        persist()
    }

    private func persist() {
        store.set(try? JSONEncoder().encode(projectors), forKey: Key.projectors)
        store.set(activeID?.uuidString, forKey: Key.active)
    }

    private static func cleaned(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
