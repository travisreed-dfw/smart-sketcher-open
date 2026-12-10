import Foundation
import SwiftData

public enum ItemKind: String, Codable, CaseIterable, Sendable {
    case image, text, drawing
}

/// Where an imported image came from. Stored as metadata only.
public enum ImportSource: String, Codable, CaseIterable, Sendable {
    case photos, files, camera, paste, dragAndDrop, shareExtension
}

/// One thing in the Library (SPEC §5). The database row holds metadata; an image's
/// pixels and every thumbnail live in files (`LibraryFiles`). Change items through
/// `LibraryStore`, which keeps files, dates and thumbnails in step.
@Model
public final class Item {
    @Attribute(.unique) public private(set) var id: UUID
    public private(set) var kindRaw: String
    public internal(set) var name: String
    public internal(set) var isFavourite: Bool
    public private(set) var createdAt: Date
    public internal(set) var modifiedAt: Date
    public private(set) var sourceRaw: String?
    /// File name of the stored original inside `LibraryFiles.itemsDirectory` (images).
    public internal(set) var fileName: String?
    /// File name of the thumbnail inside `LibraryFiles.thumbnailsDirectory`.
    public internal(set) var thumbnailName: String?
    var recipeData: Data?
    var textSpecData: Data?
    @Attribute(.externalStorage) var drawingData: Data?
    var drawingCanvasWidth: Double
    var drawingCanvasHeight: Double

    @Relationship(inverse: \Tag.items) public internal(set) var tags: [Tag]
    @Relationship(deleteRule: .cascade, inverse: \SequenceStep.item) var steps: [SequenceStep]

    init(kind: ItemKind, name: String, source: ImportSource? = nil, now: Date = .now) {
        id = UUID()
        kindRaw = kind.rawValue
        self.name = name
        isFavourite = false
        createdAt = now
        modifiedAt = now
        sourceRaw = source?.rawValue
        drawingCanvasWidth = 0
        drawingCanvasHeight = 0
        tags = []
        steps = []
    }

    public var kind: ItemKind { ItemKind(rawValue: kindRaw) ?? .image }
    public var source: ImportSource? { sourceRaw.flatMap(ImportSource.init(rawValue:)) }

    /// The saved edits; a fresh recipe if none were saved.
    public internal(set) var recipe: EditRecipe {
        get { recipeData.flatMap { try? JSONDecoder().decode(EditRecipe.self, from: $0) } ?? EditRecipe() }
        set { recipeData = try? JSONEncoder().encode(newValue) }
    }

    /// Set for text items.
    public internal(set) var textSpec: TextSpec? {
        get { textSpecData.flatMap { try? JSONDecoder().decode(TextSpec.self, from: $0) } }
        set { textSpecData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    /// Set for drawing items.
    public internal(set) var drawing: DrawingSpec? {
        get {
            drawingData.map {
                DrawingSpec(data: $0, canvasSize: CGSize(width: drawingCanvasWidth, height: drawingCanvasHeight))
            }
        }
        set {
            drawingData = newValue?.data
            drawingCanvasWidth = newValue?.canvasWidth ?? 0
            drawingCanvasHeight = newValue?.canvasHeight ?? 0
        }
    }
}

/// A user-made label. Albums are tags (SPEC §3.2), so an item can be in several.
@Model
public final class Tag {
    @Attribute(.unique) public private(set) var id: UUID
    public internal(set) var name: String
    public private(set) var createdAt: Date
    public internal(set) var items: [Item]

    init(name: String, now: Date = .now) {
        id = UUID()
        self.name = name
        createdAt = now
        items = []
    }
}

/// A step-by-step sequence: Library items in a fixed order (SPEC §3.5). The spec calls
/// this "Sequence"; the type is named `StepSequence` so it does not hide Swift's own
/// `Sequence` protocol from every file that imports this module.
@Model
public final class StepSequence {
    @Attribute(.unique) public private(set) var id: UUID
    public internal(set) var name: String
    public private(set) var createdAt: Date
    public internal(set) var modifiedAt: Date
    @Relationship(deleteRule: .cascade, inverse: \SequenceStep.sequence) var steps: [SequenceStep]

    init(name: String, now: Date = .now) {
        id = UUID()
        self.name = name
        createdAt = now
        modifiedAt = now
        steps = []
    }

    var orderedSteps: [SequenceStep] { steps.sorted { $0.position < $1.position } }

    /// The steps' items, first step first.
    public var items: [Item] { orderedSteps.compactMap(\.item) }
    public var stepCount: Int { steps.count }
}

/// One slot of a sequence. An item may appear in several sequences, or twice in one.
@Model
final class SequenceStep {
    var position: Int
    var item: Item?
    var sequence: StepSequence?

    init(position: Int, item: Item, sequence: StepSequence) {
        self.position = position
        self.item = item
        self.sequence = sequence
    }
}
