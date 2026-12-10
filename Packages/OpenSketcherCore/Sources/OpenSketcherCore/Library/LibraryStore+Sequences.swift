import Foundation
import SwiftData

/// Step-by-step sequences (SPEC §3.5): ordered references to Library items.
extension LibraryStore {
    /// All sequences, newest first.
    public func sequences() -> [StepSequence] {
        let descriptor = FetchDescriptor<StepSequence>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        return (try? context.fetch(descriptor)) ?? []
    }

    @discardableResult
    public func createSequence(named name: String? = nil, items: [Item] = []) throws -> StepSequence {
        let sequence = StepSequence(name: Self.cleaned(name) ?? Strings.defaultSequenceName)
        context.insert(sequence)
        for (position, item) in items.enumerated() {
            context.insert(SequenceStep(position: position, item: item, sequence: sequence))
        }
        try save()
        return sequence
    }

    public func rename(_ sequence: StepSequence, to name: String) throws {
        guard let name = Self.cleaned(name) else { throw LibraryError.emptyName }
        sequence.name = name
        try touch(sequence)
    }

    /// Deletes the sequence only; its items stay in the Library.
    public func delete(_ sequence: StepSequence) throws {
        context.delete(sequence)
        try save()
    }

    /// Adds a step at `position` (the end when nil). An item may appear more than once.
    public func insert(_ item: Item, into sequence: StepSequence, at position: Int? = nil) throws {
        var steps = sequence.orderedSteps
        let position = position ?? steps.count
        guard (0...steps.count).contains(position) else { throw LibraryError.stepOutOfRange }
        let step = SequenceStep(position: position, item: item, sequence: sequence)
        context.insert(step)
        steps.insert(step, at: position)
        try reorder(sequence, to: steps)
    }

    public func removeStep(at position: Int, from sequence: StepSequence) throws {
        var steps = sequence.orderedSteps
        guard steps.indices.contains(position) else { throw LibraryError.stepOutOfRange }
        context.delete(steps.remove(at: position))
        try reorder(sequence, to: steps)
    }

    /// Moves one step; `destination` is its position after the move.
    public func moveStep(from source: Int, to destination: Int, in sequence: StepSequence) throws {
        var steps = sequence.orderedSteps
        guard steps.indices.contains(source), steps.indices.contains(destination) else {
            throw LibraryError.stepOutOfRange
        }
        steps.insert(steps.remove(at: source), at: destination)
        try reorder(sequence, to: steps)
    }

    /// The build-up helper: one new item per step, each showing the drawing's strokes
    /// so far, gathered into a new sequence. Throws `featureUnavailable` while the
    /// `sequenceBuildUp` flag is off.
    @discardableResult
    public func createBuildUpSequence(from item: Item, stepCount: Int) async throws -> StepSequence {
        guard flags.isEnabled(.sequenceBuildUp) else { throw LibraryError.featureUnavailable }
        guard let drawing = item.drawing else { throw LibraryError.nothingToBuildUp }
        let specs = try DrawingBuildUp.steps(of: drawing, count: stepCount)
        guard !specs.isEmpty else { throw LibraryError.nothingToBuildUp }
        var steps: [Item] = []
        for (index, spec) in specs.enumerated() {
            let name = Strings.buildUpStepName(of: item.name, step: index + 1)
            steps.append(try await addDrawing(spec, name: name, recipe: item.recipe))
        }
        return try createSequence(named: Strings.buildUpSequenceName(of: item.name), items: steps)
    }

    private func reorder(_ sequence: StepSequence, to steps: [SequenceStep]) throws {
        for (position, step) in steps.enumerated() { step.position = position }
        try touch(sequence)
    }

    /// Closes the gaps left after steps were deleted.
    func renumber(_ sequence: StepSequence) {
        for (position, step) in sequence.orderedSteps.enumerated() { step.position = position }
    }

    private func touch(_ sequence: StepSequence) throws {
        sequence.modifiedAt = .now
        try save()
    }
}
