import Foundation
import Observation
import OpenSketcherCore
import SketcherKit

/// The remote control for the lessons on the toy's cartridges (SPEC §3.7): which
/// cartridge is in the projector, where it is in a lesson, and the user's folders.
/// One command at a time; the projector answers each in up to a couple of seconds.
@MainActor
@Observable
public final class CartridgesModel {
    /// What is in the projector's slot, as far as we know.
    public enum Slot: Equatable, Sendable {
        /// Not asked yet, or the projector could not be reached.
        case unknown
        case empty
        case cartridge(CartridgeID)
    }

    public struct ScanProgress: Equatable, Sendable {
        public var done: Int
        public var total: Int
    }

    public let store: CartridgeStore
    public private(set) var slot: Slot = .unknown
    /// Where the projector is, once a lesson has been started from here.
    public private(set) var position: LessonPosition?
    /// A command is on its way; controls wait.
    public private(set) var isWorking = false
    public private(set) var scan: ScanProgress?
    /// The last thing that went wrong, for the screen to show. Cleared on success.
    public var failure: String?

    @ObservationIgnored private let projector: ProjectorModel
    @ObservationIgnored private var scanTask: Task<Void, Never>?

    public init(store: CartridgeStore, projector: ProjectorModel) {
        self.store = store
        self.projector = projector
    }

    // MARK: What is in the projector

    public var hasProjector: Bool { projector.activeProjector != nil }

    public func isInserted(_ id: CartridgeID) -> Bool { slot == .cartridge(id) }

    /// The cartridge in the projector, if the user has not added it yet.
    public var newCartridge: CartridgeID? {
        if case let .cartridge(id) = slot, store.folder(id) == nil { id } else { nil }
    }

    /// Asks the projector which cartridge is in. Cartridges can be swapped with the
    /// projector on, so this is asked again whenever a cartridge screen opens.
    public func refresh() async {
        await perform {
            let id = try await self.projector.cartridgeID()
            let now: Slot = id.isNone ? .empty : .cartridge(id)
            if now != self.slot { self.position = nil }
            self.slot = now
        } onFailure: {
            self.slot = .unknown
            self.position = nil
        }
    }

    /// Adds a folder for the cartridge in the projector and asks how many lessons it
    /// has. Lesson 0 is the last lesson, so its number is the count.
    @discardableResult
    public func addInserted(name: String) async -> CartridgeID? {
        guard let id = newCartridge else { return nil }
        do {
            try store.add(id, name: name)
        } catch {
            failure = UserMessage.text(for: error)
            return nil
        }
        await countLessons(in: id)
        return id
    }

    public func countLessons(in id: CartridgeID) async {
        guard isInserted(id) else { return }
        await perform {
            let last = try await self.projector.lesson(.startLesson(0))
            try self.store.setLessonCount(last.lesson, for: id)
            self.position = last
        }
    }

    // MARK: Lessons

    /// Starts a lesson on the projector. The first time, also measures it: Previous
    /// from the first step lands on the last, whose number is the step count.
    public func open(lesson: Int, in id: CartridgeID) async {
        guard isInserted(id), let number = UInt16(exactly: lesson) else { return }
        await perform {
            var now = try await self.projector.lesson(.startLesson(number))
            guard now.lesson == lesson else { throw CartridgeError.unknownCartridge }
            if self.store.folder(id)?.lesson(lesson).stepCount == nil {
                let last = try await self.projector.lesson(.previousStep)
                try self.store.setStepCount(last.step, lesson: lesson, in: id)
                now = last.step > 1 ? try await self.projector.lesson(.nextStep) : last
            }
            self.position = now
        }
    }

    public func next() async { await step(.nextStep) }
    public func previous() async { await step(.previousStep) }
    public func replay() async { await step(.replaySteps) }

    private func step(_ command: Command) async {
        guard position != nil else { return }
        await perform { self.position = try await self.projector.lesson(command) }
    }

    /// Goes to a step the short way round. The projector only steps one at a time.
    public func jump(to step: Int, of count: Int) async {
        guard let from = position?.step else { return }
        let moves = Self.moves(from: from, to: step, count: count)
        await perform {
            for _ in 0..<moves.times {
                self.position = try await self.projector.lesson(moves.command)
            }
        }
    }

    /// How to get from one step to another when steps wrap at both ends.
    static func moves(from: Int, to: Int, count: Int) -> (command: Command, times: Int) {
        guard count > 0, (1...count).contains(from), (1...count).contains(to) else { return (.nextStep, 0) }
        let forward = (to - from + count) % count
        return forward <= count - forward ? (.nextStep, forward) : (.previousStep, count - forward)
    }

    // MARK: Measuring a whole cartridge

    /// Measures every lesson that has not been opened yet. Optional: lessons are
    /// otherwise measured as they are opened. Takes a few seconds a lesson.
    public func scanAll(in id: CartridgeID) {
        guard scanTask == nil, isInserted(id), !isWorking, let folder = store.folder(id) else { return }
        let lessons = folder.unmeasuredLessons
        guard !lessons.isEmpty else { return }
        isWorking = true
        scan = ScanProgress(done: 0, total: lessons.count)
        scanTask = Task { [weak self] in
            for lesson in lessons {
                guard let self, !Task.isCancelled, let number = UInt16(exactly: lesson) else { break }
                do {
                    let start = try await self.projector.lesson(.startLesson(number))
                    guard start.lesson == lesson else { throw CartridgeError.unknownCartridge }
                    let last = try await self.projector.lesson(.previousStep)
                    try self.store.setStepCount(last.step, lesson: lesson, in: id)
                    self.position = last
                    self.scan?.done += 1
                } catch {
                    self.report(error)
                    break
                }
            }
            self?.scan = nil
            self?.isWorking = false
            self?.scanTask = nil
        }
    }

    public func cancelScan() { scanTask?.cancel() }

    /// For tests: waits for a scan to end.
    func scanFinished() async { await scanTask?.value }

    // MARK: One command at a time

    private func perform(_ work: () async throws -> Void, onFailure: () -> Void = {}) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await work()
            failure = nil
        } catch {
            onFailure()
            report(error)
        }
    }

    private func report(_ error: any Error) {
        failure = (error as? SketcherError)?.userMessage ?? UserMessage.text(for: error)
    }
}
