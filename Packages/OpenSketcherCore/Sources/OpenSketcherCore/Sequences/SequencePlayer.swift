import Foundation
import Observation
import SketcherKit

/// Steps through a sequence one item at a time (SPEC §3.5): Next, Back, Restart and
/// a step counter. Each step is an ordinary full frame from the one render pipeline.
@MainActor
@Observable
public final class SequencePlayer {
    @ObservationIgnored private let renderer: ItemRenderer
    public let steps: [Item]
    /// Zero-based; meaningless when the sequence is empty.
    public private(set) var currentIndex = 0

    public init(steps: [Item], renderer: ItemRenderer) {
        self.steps = steps
        self.renderer = renderer
    }

    public convenience init(sequence: StepSequence, renderer: ItemRenderer) {
        self.init(steps: sequence.items, renderer: renderer)
    }

    public var stepCount: Int { steps.count }
    /// One-based, for "Step 2 of 5". Zero when there are no steps.
    public var stepNumber: Int { steps.isEmpty ? 0 : currentIndex + 1 }
    public var currentItem: Item? { steps.indices.contains(currentIndex) ? steps[currentIndex] : nil }
    public var canGoBack: Bool { currentIndex > 0 }
    public var canGoNext: Bool { currentIndex < steps.count - 1 }

    /// Moves forward; returns false at the last step.
    @discardableResult
    public func next() -> Bool {
        guard canGoNext else { return false }
        currentIndex += 1
        return true
    }

    /// Moves back; returns false at the first step.
    @discardableResult
    public func back() -> Bool {
        guard canGoBack else { return false }
        currentIndex -= 1
        return true
    }

    public func restart() {
        currentIndex = 0
    }

    /// The frame to send for the current step.
    public func currentFrame() async throws -> Frame {
        guard let item = currentItem else { throw RenderError.missingContent }
        return try await renderer.frame(for: item)
    }
}
