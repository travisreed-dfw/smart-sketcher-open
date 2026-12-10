import SwiftUI

/// The app's colours, named by role. All are Apple's stock system colours (SPEC
/// §3.6): the owner chose the standard look over custom, darker shades. They adapt
/// on their own to dark mode and to Increase Contrast.
enum Palette {
    /// Links, plain buttons and tinted symbols: the system tint (blue).
    static let accent = Color.accentColor
    /// The fill behind white text on the main button of a screen.
    static let prominentFill = Color.accentColor
    /// Supporting text: descriptions, footers, values.
    static let secondaryText = Color.secondary
}
