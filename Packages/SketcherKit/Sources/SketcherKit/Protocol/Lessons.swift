/// The lessons on the toy's cartridges (SPEC §3.7). The projector reads its own
/// cartridge; the app can only ask which one is in, and tell it which lesson and
/// step to show. Everything here was seen on one projector with one cartridge.

/// The id the projector reports for the cartridge in its slot: two numbers, `00_41`
/// on the cartridge we have, `00_00` with the slot empty.
public struct CartridgeID: Hashable, Codable, Sendable, CustomStringConvertible {
    public let first: Int
    public let second: Int

    public init(first: Int, second: Int) {
        self.first = first
        self.second = second
    }

    /// What an empty slot reports.
    public static let none = CartridgeID(first: 0, second: 0)
    public var isNone: Bool { self == .none }

    /// "00-41": safe in a file name, and how the id is shown.
    public var description: String {
        func two(_ value: Int) -> String { value < 10 ? "0\(value)" : "\(value)" }
        return two(first) + "-" + two(second)
    }
}

/// Where the projector is in a lesson. Steps count from 1.
public struct LessonPosition: Equatable, Sendable {
    public let lesson: Int
    public let step: Int

    public init(lesson: Int, step: Int) {
        self.lesson = lesson
        self.step = step
    }
}

/// A pretend cartridge for the virtual projector.
public struct VirtualCartridge: Equatable, Sendable {
    public var id: CartridgeID
    /// How many steps each lesson has; lesson 1 first.
    public var steps: [Int]

    public init(id: CartridgeID, steps: [Int]) {
        self.id = id
        self.steps = steps
    }

    /// The one in the demo projector.
    public static let demo = VirtualCartridge(id: CartridgeID(first: 0, second: 99), steps: [6, 5, 7, 8, 6, 9, 5, 7])
}
