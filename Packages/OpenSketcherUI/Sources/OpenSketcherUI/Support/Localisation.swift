import Foundation

/// The one way UI text is looked up, so every string lands in this package's
/// String Catalog.
func tr(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: .module)
}
