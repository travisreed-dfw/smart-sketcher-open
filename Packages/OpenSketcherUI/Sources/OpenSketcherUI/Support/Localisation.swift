import Foundation

/// The one way UI text is looked up, so every string lands in this package's
/// String Catalog (`Scripts/update_strings.py` collects the literals).
///
/// Values are inserted with `%@` placeholders, never string interpolation, so the
/// key a translator sees is the same on every run: `tr("Step %@ of %@", "\(n)", "\(m)")`.
func tr(_ key: String, _ values: String...) -> String {
    let text = Bundle.module.localizedString(forKey: key, value: key, table: nil)
    guard !values.isEmpty else { return text }
    return String(format: text, locale: .current, arguments: values)
}
