import Foundation
import OpenSketcherCore
import SwiftUI

/// The Text tool's state (SPEC §3.5): the text and its style, a live preview, the
/// legibility check, Save and Send. A saved text item stays editable.
@MainActor
@Observable
final class TextToolModel {
    private(set) var item: Item?
    var spec: TextSpec { didSet { if spec != oldValue { refresh() } } }
    private(set) var saved: TextSpec?
    let preview: LivePreview

    @ObservationIgnored private let app: AppModel

    init(app: AppModel, item: Item?) {
        self.app = app
        self.item = item
        let spec = item?.textSpec ?? TextSpec()
        self.spec = spec
        saved = item == nil ? nil : spec
        preview = LivePreview(renderer: app.library.renderer)
    }

    var isAvailable: Bool { app.flags[.textTool] }
    /// More fonts, favourites and recents (SPEC §3.5). Off: the seven styles only.
    var offersFontLibrary: Bool { app.flags[.fontLibrary] }
    var isEmpty: Bool { spec.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var hasChanges: Bool { !isEmpty && spec != saved }
    var legibility: TextLegibility? { isEmpty ? nil : spec.legibility }

    /// The warnings to show under the preview, most important first.
    var warnings: [String] {
        guard let legibility else { return [] }
        var warnings: [String] = []
        if legibility.isClipped { warnings.append(tr("The text doesn't fit and will be cut off. Make it smaller or shorter.")) }
        if legibility.isTooSmall { warnings.append(tr("The text is too small to read on the projector. Make it bigger.")) }
        return warnings
    }

    func load() async {
        await preview.render(.text(spec))
    }

    private func refresh() {
        preview.update(.text(spec))
    }

    /// Saves a new item or updates the existing one. Returns nil if there is nothing
    /// to save or saving failed.
    @discardableResult
    func save() async -> Item? {
        guard isAvailable, !isEmpty else { return nil }
        let spec = spec
        do {
            if let item {
                if spec != saved { try await app.library.updateText(spec, for: item) }
            } else {
                item = try await app.library.addText(spec)
                Announcer.say(tr("Saved to your Library"))
            }
            saved = spec
            if offersFontLibrary { app.fonts.noteUsed(spec.font) }
            return item
        } catch {
            app.report(error)
            return nil
        }
    }

    @discardableResult
    func send() async -> Bool {
        guard let item = await save() else { return false }
        return await app.send(item)
    }
}
