import Foundation
import OpenSketcherCore
import SketcherKit
import SwiftUI

/// The sequence builder's state (SPEC §3.5): the ordered steps and the edits to them.
@MainActor
@Observable
final class SequenceBuilderModel {
    let sequence: StepSequence
    private(set) var steps: [Item]
    var name: String

    @ObservationIgnored private let app: AppModel

    init(app: AppModel, sequence: StepSequence) {
        self.app = app
        self.sequence = sequence
        steps = sequence.items
        name = sequence.name
    }

    var isAvailable: Bool { app.flags[.sequences] }
    var canPlay: Bool { !steps.isEmpty }

    func reload() {
        steps = sequence.items
    }

    /// Saves the name field; an empty name goes back to the saved one.
    func commitName() {
        guard name != sequence.name else { return }
        do {
            try app.library.rename(sequence, to: name)
        } catch {
            app.report(error)
        }
        name = sequence.name
    }

    func add(_ items: [Item]) {
        change { for item in items { try app.library.insert(item, into: sequence) } }
        if !items.isEmpty { Announcer.say(tr("Steps added: %@", "\(items.count)")) }
    }

    func remove(at position: Int) {
        change { try app.library.removeStep(at: position, from: sequence) }
    }

    func remove(atOffsets offsets: IndexSet) {
        change { for position in offsets.sorted(by: >) { try app.library.removeStep(at: position, from: sequence) } }
    }

    /// `destination` is the step's position after the move.
    func move(from source: Int, to destination: Int) {
        guard source != destination else { return }
        change { try app.library.moveStep(from: source, to: destination, in: sequence) }
    }

    /// SwiftUI's `onMove`: `offset` is where the steps land in the list as it was.
    func move(fromOffsets offsets: IndexSet, toOffset offset: Int) {
        guard let source = offsets.first, offsets.count == 1 else { return }
        move(from: source, to: offset > source ? offset - 1 : offset)
    }

    func canMoveUp(_ position: Int) -> Bool { position > 0 && position < steps.count }
    func canMoveDown(_ position: Int) -> Bool { position >= 0 && position < steps.count - 1 }

    func moveUp(_ position: Int) {
        guard canMoveUp(position) else { return }
        move(from: position, to: position - 1)
        Announcer.say(tr("Moved to step %@", "\(position)"))
    }

    func moveDown(_ position: Int) {
        guard canMoveDown(position) else { return }
        move(from: position, to: position + 1)
        Announcer.say(tr("Moved to step %@", "\(position + 2)"))
    }

    private func change(_ action: () throws -> Void) {
        guard isAvailable else { return }
        do { try action() } catch { app.report(error) }
        reload()
    }
}

/// The step player's state (SPEC §3.5). A step is sent only when the user asks:
/// Next, Back, Restart or Send. Nothing advances on a timer (SPEC §3.6).
@MainActor
@Observable
final class SequencePlayerModel {
    let player: SequencePlayer
    let preview: LivePreview
    let name: String
    /// The step most recently delivered to the projector, zero-based.
    private(set) var sentIndex: Int?
    private(set) var isBusy = false

    @ObservationIgnored private let app: AppModel

    init(app: AppModel, sequence: StepSequence) {
        self.app = app
        name = sequence.name
        player = SequencePlayer(sequence: sequence, renderer: app.library.renderer)
        preview = LivePreview(renderer: app.library.renderer)
    }

    var isAvailable: Bool { app.flags[.sequences] }
    var isEmpty: Bool { player.stepCount == 0 }
    var canGoNext: Bool { player.canGoNext && !isBusy }
    var canGoBack: Bool { player.canGoBack && !isBusy }
    var canRestart: Bool { player.currentIndex > 0 && !isBusy }
    var isCurrentStepSent: Bool { sentIndex == player.currentIndex }
    var stepText: String { tr("Step %@ of %@", "\(player.stepNumber)", "\(player.stepCount)") }

    func load() async {
        await showCurrent()
    }

    func next() async {
        guard canGoNext, player.next() else { return }
        await stepChanged()
    }

    func back() async {
        guard canGoBack, player.back() else { return }
        await stepChanged()
    }

    func restart() async {
        guard canRestart else { return }
        player.restart()
        await stepChanged()
    }

    private func stepChanged() async {
        Announcer.say(stepText)
        await showCurrent()
        await sendCurrent()
    }

    private func showCurrent() async {
        guard let item = player.currentItem, let source = try? app.library.renderer.source(for: item) else {
            preview.clear()
            return
        }
        await preview.render(source, recipe: item.recipe)
    }

    /// Sends the step on screen. Returns true when it arrived.
    @discardableResult
    func sendCurrent() async -> Bool {
        guard isAvailable, !isBusy, let item = player.currentItem else { return false }
        isBusy = true
        defer { isBusy = false }
        let index = player.currentIndex
        do {
            let frame = try await player.currentFrame()
            let arrived = await app.send(frame, itemID: item.id)
            if arrived { sentIndex = index }
            return arrived
        } catch {
            app.report(error)
            return false
        }
    }
}
