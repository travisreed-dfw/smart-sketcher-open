import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// One sRGB colour, with the arithmetic WCAG uses.
struct Shade: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    init(_ hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    var luminance: Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// The WCAG contrast ratio between two colours, from 1 to 21.
    func contrast(with other: Shade) -> Double {
        let (lighter, darker) = (max(luminance, other.luminance), min(luminance, other.luminance))
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// This colour laid over another at the given opacity.
    func over(_ background: Shade, opacity: Double) -> Shade {
        func mix(_ top: Double, _ bottom: Double) -> UInt32 { UInt32((top * opacity + bottom * (1 - opacity)) * 255 + 0.5) }
        return Shade(mix(red, background.red) << 16 | mix(green, background.green) << 8 | mix(blue, background.blue))
    }
}

/// A colour in its four forms: light and dark, each normal and Increase Contrast.
struct Swatch: Sendable {
    let light: Shade
    let dark: Shade
    let lightHighContrast: Shade
    let darkHighContrast: Shade

    func shade(dark isDark: Bool, highContrast: Bool) -> Shade {
        switch (isDark, highContrast) {
        case (false, false): light
        case (true, false): dark
        case (false, true): lightHighContrast
        case (true, true): darkHighContrast
        }
    }

    var color: Color {
        #if canImport(UIKit)
        Color(uiColor: UIColor { traits in
            let shade = shade(dark: traits.userInterfaceStyle == .dark, highContrast: traits.accessibilityContrast == .high)
            return UIColor(red: shade.red, green: shade.green, blue: shade.blue, alpha: 1)
        })
        #else
        Color(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [
                .aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
            ])
            let shade = shade(
                dark: match == .darkAqua || match == .accessibilityHighContrastDarkAqua,
                highContrast: match == .accessibilityHighContrastAqua || match == .accessibilityHighContrastDarkAqua
            )
            return NSColor(srgbRed: shade.red, green: shade.green, blue: shade.blue, alpha: 1)
        })
        #endif
    }
}

/// The app's few custom colours (SPEC §3.6). The system's default blue and its
/// secondary grey do not reach 4.5:1 for body text, so the app uses these instead;
/// `PaletteTests` checks every one against the backgrounds it is drawn on.
enum Palette {
    /// Links, plain buttons and tinted symbols.
    static let accentSwatch = Swatch(
        light: Shade(0x0A4DB5), dark: Shade(0x6CB0FF), lightHighContrast: Shade(0x083F94), darkHighContrast: Shade(0x9CCBFF)
    )
    /// The fill behind white text on the main button of a screen.
    static let prominentSwatch = Swatch(
        light: Shade(0x0B57C9), dark: Shade(0x1668E3), lightHighContrast: Shade(0x083F94), darkHighContrast: Shade(0x1668E3)
    )
    /// Supporting text: descriptions, footers, values.
    static let secondarySwatch = Swatch(
        light: Shade(0x55555A), dark: Shade(0xB4B4B9), lightHighContrast: Shade(0x333337), darkHighContrast: Shade(0xD6D6DB)
    )

    static let accent = accentSwatch.color
    static let prominentFill = prominentSwatch.color
    static let secondaryText = secondarySwatch.color
}
