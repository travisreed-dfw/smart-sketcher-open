/// Why a Library change was refused. `UserMessage` turns these into words.
public enum LibraryError: Error, Equatable, Sendable {
    /// A name that is empty once trimmed.
    case emptyName
    /// Another tag already has this name (ignoring case).
    case duplicateTagName
    /// The feature behind this call is switched off.
    case featureUnavailable
    /// The build-up helper needs a drawing with at least one stroke.
    case nothingToBuildUp
    /// A step position outside the sequence.
    case stepOutOfRange
}
